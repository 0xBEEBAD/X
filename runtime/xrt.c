#define _CRT_SECURE_NO_WARNINGS

#include <fcntl.h>
#include <inttypes.h>
#include <io.h>
#include <stddef.h>
#include <stdarg.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#define WIN32_LEAN_AND_MEAN
#include <windows.h>

typedef struct XValue XValue;

enum {
    XV_INT = 0,
    XV_BOOL = 1,
    XV_STR = 2,
    XV_ARRAY = 3,
    XV_RECORD = 4,
    XV_ENUM = 5,
    XV_I64_ARRAY = 6
};

typedef struct {
    const char* bytes;
    int64_t len;
} XString;

typedef struct {
    XValue** items;
    int64_t len;
    int64_t cap;
} XArray;

typedef struct {
    int64_t* items;
    int64_t len;
    int64_t cap;
} XIntArray;

typedef struct {
    const char* type_name;
    int64_t count;
    const char* const* field_names;
    XValue** values;
} XRecord;

typedef struct {
    const char* enum_name;
    const char* variant_name;
    int64_t count;
    XValue** values;
} XEnum;

struct XValue {
    int tag;
    union {
        int64_t i;
        XString str;
        XArray array;
        XIntArray i64_array;
        XRecord record;
        XEnum en;
    } u;
};

/* compiler/llvm.x reads these fields directly for unboxed [i64] arrays. */
_Static_assert(offsetof(XValue, u) == 8, "LLVM emitter expects the XValue union at offset 8");
_Static_assert(sizeof(XValue) == 40, "LLVM emitter expects a 40-byte stack array header");
_Static_assert(offsetof(XIntArray, items) == 0, "LLVM emitter expects items at offset 0 of XIntArray");
_Static_assert(offsetof(XIntArray, len) == 8, "LLVM emitter expects len at offset 8 of XIntArray");
_Static_assert(offsetof(XIntArray, cap) == 16, "LLVM emitter expects cap at union offset 16");
_Static_assert(XV_I64_ARRAY == 6, "LLVM emitter expects the XV_I64_ARRAY tag value");

static XValue** g_args = NULL;
static int64_t g_argc = 0;
static int g_binary_stdio = 0;

static void use_binary_stdio(void) {
    if (g_binary_stdio) return;
    _setmode(_fileno(stdout), _O_BINARY);
    _setmode(_fileno(stderr), _O_BINARY);
    g_binary_stdio = 1;
}

static _Noreturn void internal_fail(const char* format, ...) {
    va_list args;
    use_binary_stdio();
    fflush(stdout);
    fputs("xrt: internal error: ", stderr);
    va_start(args, format);
    vfprintf(stderr, format, args);
    va_end(args);
    fputc('\n', stderr);
    fflush(stderr);
    exit(1);
}

static void* xmalloc(size_t size) {
    void* memory = malloc(size == 0 ? 1 : size);
    if (memory == NULL) internal_fail("out of memory");
    return memory;
}

static void* xrealloc(void* memory, size_t size) {
    void* grown = realloc(memory, size == 0 ? 1 : size);
    if (grown == NULL) internal_fail("out of memory");
    return grown;
}

static XValue* value_new(int tag) {
    XValue* value = xmalloc(sizeof(XValue));
    value->tag = tag;
    return value;
}

static XValue* string_value(const char* bytes, int64_t len) {
    XValue* value = value_new(XV_STR);
    value->u.str.bytes = bytes;
    value->u.str.len = len;
    return value;
}

static XValue* string_copy(const char* bytes, int64_t len) {
    char* copy = xmalloc((size_t)len + 1);
    if (len > 0) memcpy(copy, bytes, (size_t)len);
    copy[(size_t)len] = '\0';
    return string_value(copy, len);
}

static void require_string(XValue* value, const char* where) {
    if (value == NULL || value->tag != XV_STR) internal_fail("%s expected a str value", where);
}

static void require_array(XValue* value, const char* where) {
    if (value == NULL || (value->tag != XV_ARRAY && value->tag != XV_I64_ARRAY)) {
        internal_fail("%s expected an array value", where);
    }
}

static int64_t utf8_next(const unsigned char* bytes, int64_t len, int64_t pos, int64_t* cp) {
    unsigned char b0 = bytes[pos];
    int64_t left = len - pos;
    if (b0 < 0x80) {
        *cp = b0;
        return 1;
    }
    if ((b0 & 0xE0) == 0xC0 && left >= 2 && (bytes[pos + 1] & 0xC0) == 0x80) {
        *cp = ((int64_t)(b0 & 0x1F) << 6) | (int64_t)(bytes[pos + 1] & 0x3F);
        return 2;
    }
    if ((b0 & 0xF0) == 0xE0 && left >= 3
        && (bytes[pos + 1] & 0xC0) == 0x80 && (bytes[pos + 2] & 0xC0) == 0x80) {
        *cp = ((int64_t)(b0 & 0x0F) << 12)
            | ((int64_t)(bytes[pos + 1] & 0x3F) << 6)
            | (int64_t)(bytes[pos + 2] & 0x3F);
        return 3;
    }
    if ((b0 & 0xF8) == 0xF0 && left >= 4
        && (bytes[pos + 1] & 0xC0) == 0x80 && (bytes[pos + 2] & 0xC0) == 0x80
        && (bytes[pos + 3] & 0xC0) == 0x80) {
        *cp = ((int64_t)(b0 & 0x07) << 18)
            | ((int64_t)(bytes[pos + 1] & 0x3F) << 12)
            | ((int64_t)(bytes[pos + 2] & 0x3F) << 6)
            | (int64_t)(bytes[pos + 3] & 0x3F);
        return 4;
    }
    *cp = b0;
    return 1;
}

static int64_t utf8_count(const unsigned char* bytes, int64_t len) {
    int64_t count = 0;
    int64_t pos = 0;
    int64_t cp = 0;
    while (pos < len) {
        pos += utf8_next(bytes, len, pos, &cp);
        count++;
    }
    return count;
}

static int64_t utf8_offset(const unsigned char* bytes, int64_t len, int64_t index) {
    int64_t pos = 0;
    int64_t cp = 0;
    while (index > 0 && pos < len) {
        pos += utf8_next(bytes, len, pos, &cp);
        index--;
    }
    return pos;
}

static int utf8_valid(const unsigned char* bytes, int64_t len) {
    int64_t pos = 0;
    while (pos < len) {
        unsigned char b0 = bytes[pos];
        if (b0 < 0x80) {
            pos++;
        } else if (b0 >= 0xC2 && b0 <= 0xDF) {
            if (pos + 1 >= len || (bytes[pos + 1] & 0xC0) != 0x80) return 0;
            pos += 2;
        } else if (b0 >= 0xE0 && b0 <= 0xEF) {
            unsigned char b1;
            unsigned char b2;
            if (pos + 2 >= len) return 0;
            b1 = bytes[pos + 1];
            b2 = bytes[pos + 2];
            if ((b1 & 0xC0) != 0x80 || (b2 & 0xC0) != 0x80) return 0;
            if (b0 == 0xE0 && b1 < 0xA0) return 0;
            if (b0 == 0xED && b1 >= 0xA0) return 0;
            pos += 3;
        } else if (b0 >= 0xF0 && b0 <= 0xF4) {
            unsigned char b1;
            unsigned char b2;
            unsigned char b3;
            if (pos + 3 >= len) return 0;
            b1 = bytes[pos + 1];
            b2 = bytes[pos + 2];
            b3 = bytes[pos + 3];
            if ((b1 & 0xC0) != 0x80 || (b2 & 0xC0) != 0x80 || (b3 & 0xC0) != 0x80) return 0;
            if (b0 == 0xF0 && b1 < 0x90) return 0;
            if (b0 == 0xF4 && b1 >= 0x90) return 0;
            pos += 4;
        } else {
            return 0;
        }
    }
    return 1;
}

void x_fault(const char* code, const char* message, int64_t line, int64_t col, const char* source);

void x_set_args(int argc, char** argv) {
    int64_t count = argc > 1 ? (int64_t)argc - 1 : 0;
    g_args = NULL;
    g_argc = 0;
    if (count <= 0 || argv == NULL) return;
    g_args = xmalloc((size_t)count * sizeof(XValue*));
    for (int64_t i = 0; i < count; i++) {
        const char* arg = argv[i + 1];
        g_args[i] = arg != NULL ? string_copy(arg, (int64_t)strlen(arg)) : string_copy("", 0);
    }
    g_argc = count;
}

int64_t x_argc(void) {
    return g_argc;
}

XValue* x_arg(int64_t index, int64_t line, int64_t col, const char* source) {
    if (index < 0 || index >= g_argc) {
        x_fault("X-VALUE-RANGE", "argument index is out of range", line, col, source);
    }
    return g_args[index];
}

XValue* x_box_int(int64_t value) {
    XValue* boxed = value_new(XV_INT);
    boxed->u.i = value;
    return boxed;
}

XValue* x_box_bool(int64_t value) {
    XValue* boxed = value_new(XV_BOOL);
    boxed->u.i = value != 0 ? 1 : 0;
    return boxed;
}

int64_t x_unbox_int(XValue* value) {
    if (value == NULL || value->tag != XV_INT) internal_fail("x_unbox_int expected an int value");
    return value->u.i;
}

int64_t x_unbox_bool(XValue* value) {
    if (value == NULL || value->tag != XV_BOOL) internal_fail("x_unbox_bool expected a bool value");
    return value->u.i != 0 ? 1 : 0;
}

XValue* x_str_lit(const char* bytes, int64_t len) {
    if (len < 0) internal_fail("x_str_lit received a negative length");
    if (bytes == NULL) {
        if (len != 0) internal_fail("x_str_lit received a null literal");
        bytes = "";
    }
    return string_value(bytes, len);
}

XValue* x_str_concat(XValue* a, XValue* b) {
    int64_t alen;
    int64_t blen;
    int64_t total;
    char* buffer;
    require_string(a, "x_str_concat");
    require_string(b, "x_str_concat");
    alen = a->u.str.len;
    blen = b->u.str.len;
    if (alen > INT64_MAX - blen) internal_fail("string concatenation is too large");
    total = alen + blen;
    buffer = xmalloc((size_t)total + 1);
    if (alen > 0) memcpy(buffer, a->u.str.bytes, (size_t)alen);
    if (blen > 0) memcpy(buffer + alen, b->u.str.bytes, (size_t)blen);
    buffer[(size_t)total] = '\0';
    return string_value(buffer, total);
}

int64_t x_str_len_cp(XValue* s) {
    require_string(s, "x_str_len_cp");
    return utf8_count((const unsigned char*)s->u.str.bytes, s->u.str.len);
}

int64_t x_utf8_len(XValue* s) {
    require_string(s, "x_utf8_len");
    return s->u.str.len;
}

XValue* x_char_at(XValue* s, int64_t index, int64_t line, int64_t col, const char* source) {
    const unsigned char* bytes;
    int64_t len;
    int64_t count;
    int64_t start;
    int64_t end;
    require_string(s, "x_char_at");
    bytes = (const unsigned char*)s->u.str.bytes;
    len = s->u.str.len;
    count = utf8_count(bytes, len);
    if (index < 0 || index >= count) {
        x_fault("X-VALUE-RANGE", "char_at index is out of range", line, col, source);
    }
    start = utf8_offset(bytes, len, index);
    end = utf8_offset(bytes, len, index + 1);
    return string_value(end == start ? "" : s->u.str.bytes + start, end - start);
}

XValue* x_substring(XValue* s, int64_t start, int64_t end, int64_t line, int64_t col, const char* source) {
    const unsigned char* bytes;
    int64_t len;
    int64_t count;
    int64_t byte_start;
    int64_t byte_end;
    require_string(s, "x_substring");
    bytes = (const unsigned char*)s->u.str.bytes;
    len = s->u.str.len;
    count = utf8_count(bytes, len);
    if (start < 0 || start > end || end > count) {
        x_fault("X-VALUE-RANGE", "substring bounds are out of range", line, col, source);
    }
    byte_start = utf8_offset(bytes, len, start);
    byte_end = utf8_offset(bytes, len, end);
    return string_value(byte_end == byte_start ? "" : s->u.str.bytes + byte_start, byte_end - byte_start);
}

int64_t x_ord(XValue* s, int64_t line, int64_t col, const char* source) {
    const unsigned char* bytes;
    int64_t len;
    int64_t cp = 0;
    int64_t consumed;
    require_string(s, "x_ord");
    bytes = (const unsigned char*)s->u.str.bytes;
    len = s->u.str.len;
    if (len == 0) {
        x_fault("X-VALUE-RANGE", "ord needs exactly one character", line, col, source);
    }
    consumed = utf8_next(bytes, len, 0, &cp);
    if (consumed != len) {
        x_fault("X-VALUE-RANGE", "ord needs exactly one character", line, col, source);
    }
    return cp;
}

XValue* x_chr(int64_t cp, int64_t line, int64_t col, const char* source) {
    char buffer[4];
    int64_t len;
    if (cp < 0 || cp > 0x10FFFF || (cp >= 0xD800 && cp <= 0xDFFF)) {
        x_fault("X-VALUE-RANGE", "chr argument is not a Unicode scalar", line, col, source);
    }
    if (cp < 0x80) {
        buffer[0] = (char)cp;
        len = 1;
    } else if (cp < 0x800) {
        buffer[0] = (char)(0xC0 | (cp >> 6));
        buffer[1] = (char)(0x80 | (cp & 0x3F));
        len = 2;
    } else if (cp < 0x10000) {
        buffer[0] = (char)(0xE0 | (cp >> 12));
        buffer[1] = (char)(0x80 | ((cp >> 6) & 0x3F));
        buffer[2] = (char)(0x80 | (cp & 0x3F));
        len = 3;
    } else {
        buffer[0] = (char)(0xF0 | (cp >> 18));
        buffer[1] = (char)(0x80 | ((cp >> 12) & 0x3F));
        buffer[2] = (char)(0x80 | ((cp >> 6) & 0x3F));
        buffer[3] = (char)(0x80 | (cp & 0x3F));
        len = 4;
    }
    return string_copy(buffer, len);
}

XValue* x_int_to_str(int64_t value) {
    char buffer[24];
    int written = snprintf(buffer, sizeof(buffer), "%" PRId64, value);
    if (written < 0 || written >= (int)sizeof(buffer)) internal_fail("x_int_to_str could not format the value");
    return string_copy(buffer, (int64_t)written);
}

static char* path_to_cstr(XValue* path, const char* where) {
    int64_t len;
    char* cstr;
    require_string(path, where);
    len = path->u.str.len;
    cstr = xmalloc((size_t)len + 1);
    if (len > 0) memcpy(cstr, path->u.str.bytes, (size_t)len);
    cstr[(size_t)len] = '\0';
    return cstr;
}

static void fault_path(XValue* path, const char* code, const char* prefix, const char* suffix,
                       int64_t line, int64_t col, const char* source) {
    int64_t plen = path->u.str.len;
    size_t prefix_len = strlen(prefix);
    size_t suffix_len = strlen(suffix);
    char* message = xmalloc(prefix_len + (size_t)plen + suffix_len + 1);
    memcpy(message, prefix, prefix_len);
    if (plen > 0) memcpy(message + prefix_len, path->u.str.bytes, (size_t)plen);
    memcpy(message + prefix_len + (size_t)plen, suffix, suffix_len + 1);
    x_fault(code, message, line, col, source);
}

int64_t x_file_exists(XValue* path) {
    char* cpath = path_to_cstr(path, "x_file_exists");
    struct _stat64 info;
    int exists = _stat64(cpath, &info) == 0 && (info.st_mode & _S_IFMT) == _S_IFREG;
    free(cpath);
    return exists ? 1 : 0;
}

XValue* x_read_file(XValue* path, int64_t line, int64_t col, const char* source) {
    char* cpath = path_to_cstr(path, "x_read_file");
    FILE* file = fopen(cpath, "rb");
    int64_t size = -1;
    int seek_ok = 0;
    char* data;
    size_t got;
    int closed;
    if (file == NULL) {
        free(cpath);
        fault_path(path, "X-IO-READ", "cannot read ", ": file not found", line, col, source);
    }
    if (_fseeki64(file, 0, SEEK_END) == 0) {
        size = (int64_t)_ftelli64(file);
        if (size >= 0 && _fseeki64(file, 0, SEEK_SET) == 0) seek_ok = 1;
    }
    if (!seek_ok) {
        fclose(file);
        free(cpath);
        fault_path(path, "X-IO-READ", "cannot read ", ": file not found", line, col, source);
    }
    data = xmalloc((size_t)size + 1);
    got = size > 0 ? fread(data, 1, (size_t)size, file) : 0;
    closed = fclose(file);
    if (got != (size_t)size || closed != 0) {
        free(data);
        free(cpath);
        fault_path(path, "X-IO-READ", "cannot read ", ": file not found", line, col, source);
    }
    data[(size_t)size] = '\0';
    if (!utf8_valid((const unsigned char*)data, size)) {
        free(data);
        free(cpath);
        fault_path(path, "X-IO-READ", "cannot read ", ": invalid UTF-8", line, col, source);
    }
    free(cpath);
    return string_value(data, size);
}

void x_write_file(XValue* path, XValue* content, int64_t line, int64_t col, const char* source) {
    char* cpath = path_to_cstr(path, "x_write_file");
    FILE* file;
    int64_t length;
    size_t written;
    int closed;
    require_string(content, "x_write_file");
    file = fopen(cpath, "wb");
    if (file == NULL) {
        free(cpath);
        fault_path(path, "X-IO-WRITE", "cannot write ", ": write failed", line, col, source);
    }
    length = content->u.str.len;
    written = length > 0 ? fwrite(content->u.str.bytes, 1, (size_t)length, file) : 0;
    closed = fclose(file);
    if (written != (size_t)length || closed != 0) {
        free(cpath);
        fault_path(path, "X-IO-WRITE", "cannot write ", ": write failed", line, col, source);
    }
    free(cpath);
}

static int64_t array_length_of(const XValue* arr) {
    if (arr->tag == XV_I64_ARRAY) return arr->u.i64_array.len;
    return arr->u.array.len;
}

static int64_t array_item_i64(const XValue* arr, int64_t index) {
    if (arr->tag == XV_I64_ARRAY) return arr->u.i64_array.items[index];
    XValue* item = arr->u.array.items[index];
    if (item == NULL || item->tag != XV_INT) internal_fail("array item is not an int");
    return item->u.i;
}

static void array_store_i64(XValue* arr, int64_t index, int64_t value) {
    if (arr->tag == XV_I64_ARRAY) {
        arr->u.i64_array.items[index] = value;
        return;
    }
    arr->u.array.items[index] = x_box_int(value);
}

static void check_array_index(XValue* arr, int64_t index, int64_t line, int64_t col, const char* source) {
    if (index < 0 || index >= array_length_of(arr)) {
        x_fault("X-INDEX-BOUNDS", "array index is out of range", line, col, source);
    }
}

XValue* x_array_new(int64_t count, XValue** items) {
    int64_t cap;
    XValue** copy;
    XValue* array;
    if (count < 0) internal_fail("x_array_new received a negative length");
    if (count > 0 && items == NULL) internal_fail("x_array_new received null items");
    array = value_new(XV_ARRAY);
    cap = count > 4 ? count : 4;
    copy = xmalloc((size_t)cap * sizeof(XValue*));
    if (count > 0) memcpy(copy, items, (size_t)count * sizeof(XValue*));
    array->u.array.items = copy;
    array->u.array.len = count;
    array->u.array.cap = cap;
    return array;
}

XValue* x_i64_array_new(int64_t count, int64_t* items) {
    int64_t cap;
    XValue* array;
    if (count < 0) internal_fail("x_i64_array_new received a negative length");
    if (count > 0 && items == NULL) internal_fail("x_i64_array_new received null items");
    if (count <= 4) {
        array = xmalloc(sizeof(XValue) + 4 * sizeof(int64_t));
        array->tag = XV_I64_ARRAY;
        array->u.i64_array.items = (int64_t*)(array + 1);
        array->u.i64_array.cap = 4;
    } else {
        array = value_new(XV_I64_ARRAY);
        cap = count;
        array->u.i64_array.items = xmalloc((size_t)cap * sizeof(int64_t));
        array->u.i64_array.cap = cap;
    }
    if (count > 0) memcpy(array->u.i64_array.items, items, (size_t)count * sizeof(int64_t));
    array->u.i64_array.len = count;
    return array;
}

XValue* x_array_index(XValue* arr, int64_t index, int64_t line, int64_t col, const char* source) {
    require_array(arr, "x_array_index");
    check_array_index(arr, index, line, col, source);
    if (arr->tag == XV_I64_ARRAY) {
        return x_box_int(arr->u.i64_array.items[index]);
    }
    return arr->u.array.items[index];
}

int64_t x_i64_array_index(XValue* arr, int64_t index, int64_t line, int64_t col, const char* source) {
    require_array(arr, "x_i64_array_index");
    check_array_index(arr, index, line, col, source);
    return array_item_i64(arr, index);
}

void x_check_index(XValue* arr, int64_t index, int64_t line, int64_t col, const char* source) {
    require_array(arr, "x_check_index");
    check_array_index(arr, index, line, col, source);
}

void x_array_set(XValue* arr, int64_t index, XValue* value, int64_t line, int64_t col, const char* source) {
    require_array(arr, "x_array_set");
    check_array_index(arr, index, line, col, source);
    if (arr->tag == XV_I64_ARRAY) {
        if (value == NULL || value->tag != XV_INT) {
            internal_fail("x_array_set expected an int value for [i64]");
        }
        arr->u.i64_array.items[index] = value->u.i;
        return;
    }
    arr->u.array.items[index] = value;
}

void x_i64_array_set(XValue* arr, int64_t index, int64_t value, int64_t line, int64_t col, const char* source) {
    require_array(arr, "x_i64_array_set");
    check_array_index(arr, index, line, col, source);
    array_store_i64(arr, index, value);
}

void x_i64_array_push(XValue* arr, int64_t value);

void x_array_push(XValue* arr, XValue* value) {
    int64_t len;
    require_array(arr, "x_array_push");
    if (arr->tag == XV_I64_ARRAY) {
        if (value == NULL || value->tag != XV_INT) {
            internal_fail("x_array_push expected an int value for [i64]");
        }
        x_i64_array_push(arr, value->u.i);
        return;
    }
    len = arr->u.array.len;
    if (len >= arr->u.array.cap) {
        int64_t cap = arr->u.array.cap > 0 ? arr->u.array.cap * 2 : 4;
        arr->u.array.items = xrealloc(arr->u.array.items, (size_t)cap * sizeof(XValue*));
        arr->u.array.cap = cap;
    }
    arr->u.array.items[len] = value;
    arr->u.array.len = len + 1;
}

void x_i64_array_push(XValue* arr, int64_t value) {
    int64_t len;
    int64_t* grown;
    require_array(arr, "x_i64_array_push");
    if (arr->tag == XV_ARRAY) {
        x_array_push(arr, x_box_int(value));
        return;
    }
    len = arr->u.i64_array.len;
    if (len >= arr->u.i64_array.cap) {
        int64_t cap = arr->u.i64_array.cap > 0 ? arr->u.i64_array.cap * 2 : 4;
        if (arr->u.i64_array.items == (int64_t*)(arr + 1)) {
            grown = xmalloc((size_t)cap * sizeof(int64_t));
            memcpy(grown, arr->u.i64_array.items, (size_t)len * sizeof(int64_t));
        } else {
            grown = xrealloc(arr->u.i64_array.items, (size_t)cap * sizeof(int64_t));
        }
        arr->u.i64_array.items = grown;
        arr->u.i64_array.cap = cap;
    }
    arr->u.i64_array.items[len] = value;
    arr->u.i64_array.len = len + 1;
}

int64_t x_array_len(XValue* arr) {
    require_array(arr, "x_array_len");
    return array_length_of(arr);
}

XValue* x_record_new(const char* type_name, int64_t count, const char* const* field_names, XValue** values) {
    XValue* record;
    if (count < 0) internal_fail("x_record_new received a negative field count");
    if (count > 0 && (field_names == NULL || values == NULL)) internal_fail("x_record_new received null fields");
    record = value_new(XV_RECORD);
    record->u.record.type_name = type_name != NULL ? type_name : "";
    record->u.record.field_names = field_names;
    record->u.record.count = count;
    record->u.record.values = NULL;
    if (count > 0) {
        XValue** copy = xmalloc((size_t)count * sizeof(XValue*));
        for (int64_t i = 0; i < count; i++) {
            if (field_names[i] == NULL) internal_fail("x_record_new received a null field name");
        }
        memcpy(copy, values, (size_t)count * sizeof(XValue*));
        record->u.record.values = copy;
    }
    return record;
}

XValue* x_field_get(XValue* rec, const char* field_name) {
    if (rec == NULL || rec->tag != XV_RECORD) internal_fail("x_field_get expected a record value");
    if (field_name == NULL) field_name = "";
    for (int64_t i = 0; i < rec->u.record.count; i++) {
        if (strcmp(rec->u.record.field_names[i], field_name) == 0) return rec->u.record.values[i];
    }
    internal_fail("field '%s' not found in record '%s'", field_name, rec->u.record.type_name);
}

XValue* x_enum_new(const char* enum_name, const char* variant_name, int64_t count, XValue** values) {
    XValue* enum_value;
    if (count < 0) internal_fail("x_enum_new received a negative payload count");
    if (count > 0 && values == NULL) internal_fail("x_enum_new received null payload values");
    enum_value = value_new(XV_ENUM);
    enum_value->u.en.enum_name = enum_name != NULL ? enum_name : "";
    enum_value->u.en.variant_name = variant_name != NULL ? variant_name : "";
    enum_value->u.en.count = count;
    enum_value->u.en.values = NULL;
    if (count > 0) {
        XValue** copy = xmalloc((size_t)count * sizeof(XValue*));
        memcpy(copy, values, (size_t)count * sizeof(XValue*));
        enum_value->u.en.values = copy;
    }
    return enum_value;
}

int64_t x_is_variant(XValue* value, const char* variant_name) {
    if (value == NULL || value->tag != XV_ENUM || variant_name == NULL) return 0;
    return strcmp(value->u.en.variant_name, variant_name) == 0 ? 1 : 0;
}

XValue* x_get_payload(XValue* value, int64_t index) {
    if (value == NULL || value->tag != XV_ENUM) internal_fail("x_get_payload expected an enum value");
    if (index < 0 || index >= value->u.en.count) {
        internal_fail("payload index %" PRId64 " is out of range for %s.%s", index,
                      value->u.en.enum_name, value->u.en.variant_name);
    }
    return value->u.en.values[index];
}

static int equal_boxed_and_i64_array(XValue* boxed, XValue* ints) {
    if (boxed->u.array.len != ints->u.i64_array.len) return 0;
    for (int64_t i = 0; i < boxed->u.array.len; i++) {
        XValue* item = boxed->u.array.items[i];
        if (item == NULL || item->tag != XV_INT || item->u.i != ints->u.i64_array.items[i]) {
            return 0;
        }
    }
    return 1;
}

int64_t x_equal(XValue* a, XValue* b) {
    if (a == b) return 1;
    if (a == NULL || b == NULL) return 0;
    if (a->tag != b->tag) {
        if (a->tag == XV_ARRAY && b->tag == XV_I64_ARRAY) {
            return equal_boxed_and_i64_array(a, b);
        }
        if (a->tag == XV_I64_ARRAY && b->tag == XV_ARRAY) {
            return equal_boxed_and_i64_array(b, a);
        }
        return 0;
    }
    switch (a->tag) {
    case XV_INT:
    case XV_BOOL:
        return a->u.i == b->u.i;
    case XV_STR:
        return a->u.str.len == b->u.str.len
            && (a->u.str.len == 0 || memcmp(a->u.str.bytes, b->u.str.bytes, (size_t)a->u.str.len) == 0);
    case XV_I64_ARRAY:
        if (a->u.i64_array.len != b->u.i64_array.len) return 0;
        for (int64_t i = 0; i < a->u.i64_array.len; i++) {
            if (a->u.i64_array.items[i] != b->u.i64_array.items[i]) return 0;
        }
        return 1;
    case XV_ARRAY:
        if (a->u.array.len != b->u.array.len) return 0;
        for (int64_t i = 0; i < a->u.array.len; i++) {
            if (!x_equal(a->u.array.items[i], b->u.array.items[i])) return 0;
        }
        return 1;
    case XV_RECORD:
        if (strcmp(a->u.record.type_name, b->u.record.type_name) != 0) return 0;
        if (a->u.record.count != b->u.record.count) return 0;
        for (int64_t i = 0; i < a->u.record.count; i++) {
            if (strcmp(a->u.record.field_names[i], b->u.record.field_names[i]) != 0) return 0;
            if (!x_equal(a->u.record.values[i], b->u.record.values[i])) return 0;
        }
        return 1;
    case XV_ENUM:
        if (strcmp(a->u.en.enum_name, b->u.en.enum_name) != 0) return 0;
        if (strcmp(a->u.en.variant_name, b->u.en.variant_name) != 0) return 0;
        if (a->u.en.count != b->u.en.count) return 0;
        for (int64_t i = 0; i < a->u.en.count; i++) {
            if (!x_equal(a->u.en.values[i], b->u.en.values[i])) return 0;
        }
        return 1;
    default:
        return 0;
    }
}

static void write_value(FILE* out, XValue* value) {
    if (value == NULL) internal_fail("cannot format a null value");
    switch (value->tag) {
    case XV_INT:
        fprintf(out, "%" PRId64, value->u.i);
        break;
    case XV_BOOL:
        fputs(value->u.i != 0 ? "true" : "false", out);
        break;
    case XV_STR:
        if (value->u.str.len > 0) fwrite(value->u.str.bytes, 1, (size_t)value->u.str.len, out);
        break;
    case XV_I64_ARRAY:
        fputc('[', out);
        for (int64_t i = 0; i < value->u.i64_array.len; i++) {
            if (i > 0) fputs(", ", out);
            fprintf(out, "%" PRId64, value->u.i64_array.items[i]);
        }
        fputc(']', out);
        break;
    case XV_ARRAY:
        fputc('[', out);
        for (int64_t i = 0; i < value->u.array.len; i++) {
            if (i > 0) fputs(", ", out);
            write_value(out, value->u.array.items[i]);
        }
        fputc(']', out);
        break;
    case XV_RECORD:
        fputs(value->u.record.type_name, out);
        fputs(" { ", out);
        for (int64_t i = 0; i < value->u.record.count; i++) {
            if (i > 0) fputs(", ", out);
            fputs(value->u.record.field_names[i], out);
            fputs(": ", out);
            write_value(out, value->u.record.values[i]);
        }
        fputs(" }", out);
        break;
    case XV_ENUM:
        fputs(value->u.en.enum_name, out);
        fputc('.', out);
        fputs(value->u.en.variant_name, out);
        if (value->u.en.count > 0) {
            fputc('(', out);
            for (int64_t i = 0; i < value->u.en.count; i++) {
                if (i > 0) fputs(", ", out);
                write_value(out, value->u.en.values[i]);
            }
            fputc(')', out);
        }
        break;
    default:
        internal_fail("unknown value tag");
    }
}

void x_print_i64(int64_t value) {
    use_binary_stdio();
    printf("%" PRId64 "\n", value);
    fflush(stdout);
}

void x_print_bool(int64_t value) {
    use_binary_stdio();
    fputs(value != 0 ? "true\n" : "false\n", stdout);
    fflush(stdout);
}

void x_print_value(XValue* value) {
    use_binary_stdio();
    write_value(stdout, value);
    fputc('\n', stdout);
    fflush(stdout);
}

static int64_t x_foreign_invoke(FARPROC proc, int64_t count, const int64_t* values) {
    switch (count) {
    case 0: return ((int64_t (*)(void))proc)();
    case 1: return ((int64_t (*)(int64_t))proc)(values[0]);
    case 2: return ((int64_t (*)(int64_t, int64_t))proc)(values[0], values[1]);
    case 3: return ((int64_t (*)(int64_t, int64_t, int64_t))proc)(values[0], values[1], values[2]);
    case 4: return ((int64_t (*)(int64_t, int64_t, int64_t, int64_t))proc)(
                     values[0], values[1], values[2], values[3]);
    case 5: return ((int64_t (*)(int64_t, int64_t, int64_t, int64_t, int64_t))proc)(
                     values[0], values[1], values[2], values[3], values[4]);
    case 6: return ((int64_t (*)(int64_t, int64_t, int64_t, int64_t, int64_t, int64_t))proc)(
                     values[0], values[1], values[2], values[3], values[4], values[5]);
    case 7: return ((int64_t (*)(int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t))proc)(
                     values[0], values[1], values[2], values[3], values[4], values[5], values[6]);
    case 8: return ((int64_t (*)(int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t))proc)(
                     values[0], values[1], values[2], values[3], values[4], values[5], values[6], values[7]);
    default: return 0;
    }
}

int64_t x_foreign_i64(XValue* name_value, XValue* args_value, int64_t line, int64_t col, const char* source) {
    const char* library_path;
    const char* name;
    char* name_buf;
    int64_t name_len;
    HMODULE library;
    FARPROC proc;
    int64_t count;
    int64_t values[8];
    int64_t i;
    require_string(name_value, "x_foreign_i64");
    require_array(args_value, "x_foreign_i64");
    name = name_value->u.str.bytes;
    name_len = name_value->u.str.len;
    name_buf = xmalloc((size_t)name_len + 1);
    if (name_len > 0) memcpy(name_buf, name, (size_t)name_len);
    name_buf[(size_t)name_len] = '\0';
    count = array_length_of(args_value);
    if (count > 8) {
        x_fault("X-FOREIGN-CALL", "foreign function has too many arguments", line, col, source);
    }
    library_path = getenv("X_FOREIGN_LIB");
    if (library_path == NULL || library_path[0] == '\0') {
        x_fault("X-FOREIGN-CALL", "foreign library is not configured", line, col, source);
    }
    library = LoadLibraryA(library_path);
    if (library == NULL) {
        x_fault("X-FOREIGN-CALL", "cannot load foreign library", line, col, source);
    }
    proc = GetProcAddress(library, name_buf);
    if (proc == NULL) {
        char message[512];
        snprintf(message, sizeof(message), "cannot find foreign helper %s", name_buf);
        x_fault("X-FOREIGN-CALL", message, line, col, source);
    }
    for (i = 0; i < count; i++) {
        if (args_value->tag == XV_I64_ARRAY) {
            values[i] = args_value->u.i64_array.items[i];
            continue;
        }
        XValue* item = args_value->u.array.items[i];
        if (item == NULL || item->tag != XV_INT) {
            internal_fail("x_foreign_i64 expected integer arguments");
        }
        values[i] = item->u.i;
    }
    return x_foreign_invoke(proc, count, values);
}

void x_fault(const char* code, const char* message, int64_t line, int64_t col, const char* source) {
    use_binary_stdio();
    fflush(stdout);
    fprintf(stderr, "%s:%" PRId64 ":%" PRId64 ": error[%s]: %s\n",
            source != NULL ? source : "",
            line,
            col,
            code != NULL ? code : "",
            message != NULL ? message : "");
    fflush(stderr);
    exit(1);
}
