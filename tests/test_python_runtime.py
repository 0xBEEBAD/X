from __future__ import annotations

import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
DEFAULT_CLANG = Path(r"C:\Program Files\LLVM\bin\clang.exe")

SCRIPTS = {
    "arithmetic.py": (
        '''# arbitrary-precision integers and Python floor division
big = 10**30 + 1
print(big)
print(big * 3)
print(big // 7, big % 7)
print(-7 // 3, -7 % 3)
print(7 // -3, 7 % -3)
print(-7 // -3, -7 % -3)
print((-10**30) // 7, (-10**30) % 7)
print(10**30 // -7, 10**30 % -7)
print(2**100)
print(0**0)
''',
        "1000000000000000000000000000001\n"
        "3000000000000000000000000000003\n"
        "142857142857142857142857142857 2\n"
        "-3 2\n"
        "-3 -2\n"
        "2 -1\n"
        "-142857142857142857142857142858 6\n"
        "-142857142857142857142857142858 -6\n"
        "1267650600228229401496703205376\n"
        "1\n",
    ),
    "control.py": (
        '''# truthiness, branches, loops and comments
total = 0
i = 1
while i <= 10:
    if i % 2 == 0:
        total = total + i
    elif i == 1:
        pass
    else:
        total = total + 100
    i = i + 1
print(total)
if 0:
    print("no")
elif "":
    print("no")
elif None:
    print("no")
else:
    print("yes")
x = 0
if not x and "ok":
    print("truthy")
''',
        "430\nyes\ntruthy\n",
    ),
    "strings.py": (
        '''print("hello", "world")
print("line1\\nline2")
print("tab\\tend")
print("quote: \\" and apostrophe: '")
print("concat" + "-" + "enated")
print("hash # inside")  # trailing comment
print(True, False, None)
print(0 and print("never"))
print(1 or print("never"))
print(0 or "fallback")
print("a" and "b")
print(len("abc"))
print()
''',
        'hello world\n'
        'line1\nline2\n'
        'tab\tend\n'
        'quote: " and apostrophe: \'\n'
        'concat-enated\n'
        'hash # inside\n'
        'True False None\n'
        '0\n'
        '1\n'
        'fallback\n'
        'b\n'
        '3\n'
        '\n',
    ),
    "precedence.py": (
        '''print(-2**2)
print(2**3**2)
print((1 + 2) * 3)
print(2 * (3 + 4) - 5)
print(1 + 2 * 3 == 7)
print(1 < 2 and 3 > 2)
print(1 < 2 or print("never"))
print(not 0, not 1, not "")
print(10 - 3 - 2)
print(100 // 10 // 2)
''',
        "-4\n512\n9\n9\nTrue\nTrue\nTrue\nTrue False True\n5\n5\n",
    ),
    "factorial.py": (
        '''n = 1
i = 1
while i <= 30:
    n = n * i
    i = i + 1
print(n)
''',
        "265252859812191058636308480000000\n",
    ),
    "extras.py": (
        '''# extra supported forms
print(1 < 2 < 3, 1 < 2 > 3, 3 >= 3 == 3, 1 != 2 != 3)
print(not 0 == 1, not (0 == 1))
print(True + 1, False * 5, True == 1, False == 0, True < 2)
print("a" < "b", "abc" == "abc", "abc" < "abd")
print("ab" * 3, 3 * "xy", "ab" * 0, "ab" * -1)
print(str(123), str(True), str(None), str("x"))
print(len("héllo"))
x = 0
if x == 0: x = 5; print("inline", x)
else: print("no")
print("semi"); print("colon")
print("tab:\\tend", "bs:\\\\")
''',
        "True False True True\n"
        "True True\n"
        "2 0 True True True\n"
        "True True True\n"
        "ababab xyxyxy  \n"
        "123 True None x\n"
        "5\n"
        "inline 5\n"
        "semi\n"
        "colon\n"
        "tab:\tend bs:\\\n",
    ),
    "functions.py": (
        '''# User-defined functions, local scopes, recursion and return.
def add(a, b):
    return a + b

def fact(n):
    if n <= 1:
        return 1
    return n * fact(n - 1)

def fib(n):
    if n < 2:
        return n
    return fib(n - 1) + fib(n - 2)

def classify(n):
    if n < 0:
        return "negative"
    elif n == 0:
        return "zero"
    return "positive"

def maybe(flag):
    if flag:
        return 42

def early(n):
    i = 0
    while i < n:
        if i == 3:
            return i * 10
        i = i + 1
    return -1

def bare_return(n):
    if n == 1:
        return
    return n + 2

def outer_global(x):
    return x + base

base = 7
print(add(2, 3))
print(fact(10))
print(fib(10))
print(classify(-5), classify(0), classify(9))
print(maybe(True), maybe(False))
print(early(10), early(2))
print(bare_return(1), bare_return(2))
print(outer_global(5))
''',
        "5\n"
        "3628800\n"
        "55\n"
        "negative zero positive\n"
        "42 None\n"
        "30 -1\n"
        "None 4\n"
        "12\n",
    ),
    "function_calls.py": (
        '''# Argument evaluation order, local parameters and global reads.
def mark(x):
    print("mark", x)
    return x

def show(a, b, c):
    print("show", a, b, c)
    return a * 100 + b * 10 + c

def bump(n):
    n = n + 1
    return n

def mutate_global(n):
    return n + x

def bound():
    print("bound")
    return 3

x = 5
print(show(mark(1), mark(2), mark(3)))
print(bump(x), x)
print(mutate_global(10))
for i in range(bound()):
    print("iter", i)
''',
        "mark 1\n"
        "mark 2\n"
        "mark 3\n"
        "show 1 2 3\n"
        "123\n"
        "6 5\n"
        "15\n"
        "bound\n"
        "iter 0\n"
        "iter 1\n"
        "iter 2\n",
    ),
    "for_range.py": (
        '''# for loops over range with one, two and three arguments.
total = 0
for i in range(5):
    total = total + i
print(total)
sum2 = 0
for i in range(2, 6):
    sum2 = sum2 + i
print(sum2)
sum3 = 0
for i in range(10, 0, -2):
    sum3 = sum3 + i
print(sum3)
sum4 = 0
for i in range(0, 7, 3):
    print("step", i)
    sum4 = sum4 + i
print(sum4)
count = 0
for i in range(3):
    for j in range(4):
        count = count + 1
print(count)
empty = 0
for i in range(5, 5):
    empty = empty + 1
print(empty)
for k in range(3):
    pass
print(k)
def sum_to(n):
    s = 0
    for i in range(1, n + 1):
        s = s + i
    return s
def first_even(n):
    for i in range(n):
        if i % 2 == 0 and i > 0:
            return i
    return -1
print(sum_to(10))
print(first_even(7), first_even(1))
i = 99
def loop_local():
    for i in range(2):
        pass
    return i
print(loop_local(), i)
''',
        "10\n"
        "14\n"
        "30\n"
        "step 0\n"
        "step 3\n"
        "step 6\n"
        "9\n"
        "12\n"
        "0\n"
        "2\n"
        "55\n"
        "2 -1\n"
        "1 99\n",
    ),
    'containers.py': (
        r'''# lists and tuples: literals, indexing, mutation, len, truthiness, equality, repr
print([])
print([1, 2, 3,])
print(len([]), len([1, 2, 3]))
xs = [1, 2, 3]
ys = xs
zs = [1, 2, 3]
print(xs[0], xs[2], xs[-1], xs[-3])
ys.append(4)
print(xs, ys, zs, len(xs))
print(ys.append(5))
ys[0] = 100
ys[-1] = 500
print(xs, zs)
xs[1] = xs[2] + xs[0]
print(xs, zs)
nested = [[1, 2], [3, 4]]
row = nested[1]
row[0] = 33
nested[0][1] = 22
print(nested, row, nested[0][0])
print([], [1], [[2, [3]]])
print([True, False, None, 123456789012345678901234567890, "a", "b'c", "d\"e"])
print(bool([]), bool([0]), bool(()), bool((1,)), bool(), bool(1), bool(""))
print([] == [], [1, 2] == [1, 2], [1, 2] == [2, 1], [1, 2] != [1, 3])
print([1, [2, 3]] == [1, [2, 3]], [1, [2, 3]] == [1, [2, 4]])
print([1, 2] == (1, 2), (1, 2) == [1, 2], (1,) == (1, 2))
if []:
    print("bad")
else:
    print("empty-false")
if [0]:
    print("nonempty-true")
print([] or "empty-default", [1] and "nonempty")
t = ()
print(t, len(t), bool(t))
u = (1,)
print(u, len(u), bool(u), u[0], u[-1])
v = (1, 2, "a", True, None)
print(v, len(v), v[1], v[-2])
w = (1, (2, 3), [4, 5])
print(w, w[1][0], w[2][-1], w[-1][0])
print((1, 2) == (1, 2), (1, 2) == (2, 1), (1, 2) != (1, 3))
print((1, [2, 3]) == (1, [2, 3]), (1, [2, 3]) == (1, [2, 4]))
print(not (), () or "empty-tuple")
print([1, 2] < [1, 3], [1, 2] <= [1, 2], [2] > [1, 9], [1, 2] >= [1, 2])
print((1, 2) < (1, 3), (1, 2) <= (1, 2))
s = "héllo"
print(len(s), s[0], s[1], s[-1], s[-5])
t2 = "a\nb\tc"
print(len(t2), t2[1] == "\n", t2[2] == "\t")
print("abc"[1], "abc"[-2])
esc = ["a'b", "c\"d", "line\nbreak", "tab\there", "back\\slash", ""]
print(esc)
print((esc[0], esc[1], esc[2]))
print(str(esc))
print(str((1, "x")))
''',
        '[]\n'
        '[1, 2, 3]\n'
        '0 3\n'
        '1 3 3 1\n'
        '[1, 2, 3, 4] [1, 2, 3, 4] [1, 2, 3] 4\n'
        'None\n'
        '[100, 2, 3, 4, 500] [1, 2, 3]\n'
        '[100, 103, 3, 4, 500] [1, 2, 3]\n'
        '[[1, 22], [33, 4]] [33, 4] 1\n'
        '[] [1] [[2, [3]]]\n'
        '[True, False, None, 123456789012345678901234567890, \'a\', "b\'c", \'d"e\']\n'
        'False True False True False True False\n'
        'True True False True\n'
        'True False\n'
        'False False False\n'
        'empty-false\n'
        'nonempty-true\n'
        'empty-default nonempty\n'
        '() 0 False\n'
        '(1,) 1 True 1 1\n'
        "(1, 2, 'a', True, None) 5 2 True\n"
        '(1, (2, 3), [4, 5]) 2 5 4\n'
        'True False True\n'
        'True False\n'
        'True empty-tuple\n'
        'True True True True\n'
        'True True\n'
        '5 h é o h\n'
        '5 True False\n'
        'b b\n'
        '["a\'b", \'c"d\', \'line\\nbreak\', \'tab\\there\', \'back\\\\slash\', \'\']\n'
        '("a\'b", \'c"d\', \'line\\nbreak\')\n'
        '["a\'b", \'c"d\', \'line\\nbreak\', \'tab\\there\', \'back\\\\slash\', \'\']\n'
        "(1, 'x')\n"
    ),
    'iter_control.py': (
        r'''# for over list, tuple and string; break, continue, return and mutation during iteration
def values():
    return [10, 20, 30]

def inner():
    total = 0
    for x in [1, 2, 3, 4]:
        if x == 2:
            continue
        if x == 4:
            break
        total = total + x
    return total

def find(xs, target):
    for x in xs:
        if x == target:
            return [x, len(xs)]
    return None

def collect(n):
    out = []
    i = 0
    while i < n:
        out.append(i * i)
        i = i + 1
    return out

total = 0
for x in values():
    total = total + x
print(total)
print(inner())
print(find([1, 2, 3], 2))
print(find([1, 2, 3], 9))
print(collect(5))
print(collect(0))
for x in (5, 6, 7):
    print(x)
for ch in "aé":
    print(ch)
for x in []:
    print("never")
for x in ():
    print("never")
for ch in "":
    print("never")
print("done")
x = "global"
def local_scope():
    for x in [1, 2]:
        pass
    return x
print(local_scope(), x)
i = 0
total = 0
while i < 10:
    i = i + 1
    if i % 2 == 0:
        continue
    if i > 7:
        break
    total = total + i
print(total, i)
outer = 0
while outer < 3:
    outer = outer + 1
    inner_i = 0
    while inner_i < 5:
        inner_i = inner_i + 1
        if inner_i == 2:
            continue
        if inner_i == 4:
            break
        print(outer, inner_i)
print("after", outer)
count = 0
for a in [1, 2, 3]:
    for b in [10, 20]:
        if b == 20:
            break
        count = count + a + b
    if a == 2:
        continue
    if a == 3:
        break
print(count)
for item in [1, 2, 3, 4, 5]:
    if item == 2:
        continue
    if item == 4:
        break
    print("item", item)
print("last", item)
xs2 = [1, 2]
for item in xs2:
    print(item)
    if item == 1:
        xs2.append(3)
print("final", xs2)
for pair in [[1, 2], [3, 4]]:
    print(pair[0] + pair[1])
''',
        '60\n'
        '4\n'
        '[2, 3]\n'
        'None\n'
        '[0, 1, 4, 9, 16]\n'
        '[]\n'
        '5\n'
        '6\n'
        '7\n'
        'a\n'
        'é\n'
        'done\n'
        '2 global\n'
        '16 9\n'
        '1 1\n'
        '1 3\n'
        '2 1\n'
        '2 3\n'
        '3 1\n'
        '3 3\n'
        'after 3\n'
        '36\n'
        'item 1\n'
        'item 3\n'
        'last 4\n'
        '1\n'
        '2\n'
        '3\n'
        'final [1, 2, 3]\n'
        '3\n'
        '7\n'
    ),
    'dicts.py': (
        r'''# dictionaries: literals, indexing, mutation, methods and iteration
print({})
print({}, len({}), bool({}), str({}))
print({"a": 1, "b": 2})
d = {"a": 1, "b": 2}
print(len(d), bool(d), d["a"], d["b"], str(d))
d["c"] = 3
d["a"] = 10
print(d, d["a"], d["c"])
print(d.get("a"), d.get("b"), d.get("missing"), d.get("missing", 99))
print(d.get("a", 99), d.get("missing", [1, 2]))
print({}.get("x"), {}.get("x", 5), {"x": 0}.get("x"))
d["a"] = d["b"] + d["c"]
print(d)
lit = {"x": 1, "y": 2, "x": 3,}
print(lit, len(lit))
weird = {1: "int", True: "bool", "1": "str", None: "none", ("t", 1): "tuple", 123456789012345678901234567890: "big"}
print(len(weird), weird[1], weird[True], weird["1"], weird[None], weird[("t", 1)], weird[123456789012345678901234567890])
print({("t", True): "pair"}[("t", 1)])
print({True: "t", 1: "one"}, {0: "zero", False: "false"})
print({"a": {"b": [1, 2]}, "c": (3, 4)})
print({1: [True, None], "k": "v'q"})
print({"q": "a'b", "d": 'c"d', "both": "a'b\"c", "n": "line\nbreak", "t": "tab\there", "s": "back\\slash"})
empty = dict()
empty["k"] = 1
other = dict()
print(empty, other, len(empty), len(other))
alias = d
alias["a"] = 77
alias["new"] = 5
print(d["a"], alias["a"], d["new"], alias["new"], len(d))
nested = {"xs": [1, 2], "inner": {"n": 1}}
ref = nested["xs"]
ref.append(3)
nested["inner"]["n"] = 2
nested["inner"]["m"] = 3
print(nested, ref, len(nested["inner"]))
nested["xs"][0] = 9
nested["xs"].append(4)
print(nested["xs"], ref)
fallback = [1, 2]
got = {"a": 2}.get("missing", fallback)
got.append(3)
print(fallback, got)
left = {"a": 1, "b": 2}
right = {"b": 2, "a": 1}
print(left == right, left == {"a": 1, "b": 3}, left != {"a": 1, "b": 3}, left == ["a", 1])
print({"n": {"x": 1, "y": 2}} == {"n": {"y": 2, "x": 1}})
print({"k": [1, {"z": 2}]} == {"k": [1, {"z": 2}]})
print([{"a": 1}] == [{"a": 1}], ({"a": 1},) == ({"a": 1},))
print({1: "x"} == {True: "x"}, {1: "x"} == {True: "y"})
print(bool({}), bool({"a": 0}), {} or "fallback", {"a": 0} and "nonempty")
if {}:
    print("bad")
else:
    print("empty-false")
if {"a": 0}:
    print("nonempty-true")
state = {"n": 0}
while state["n"] < 3:
    state["n"] = state["n"] + 1
print(state, state["n"])
table = {"a": 10, "b": 20, "c": 30}
print(len(table.keys()), len(table.values()), len(table.items()))
print("a" in table.keys(), "z" in table.keys(), 10 in table.values(), 99 in table.values())
for k in table.keys():
    print("key", k)
for v in table.values():
    print("value", v)
for pair in table.items():
    print("pair", pair[0], pair[1], len(pair))
print(("a", 10) in table.items(), ("a", 99) in table.items(), ["a", 10] in table.items())
for k in table:
    print("iter", k, table[k])
total = 0
for k in table:
    total = total + table[k]
print("total", total)
for k in table:
    if k == "b":
        continue
    if k == "c":
        break
    print("control", k)
for k in table:
    table[k] = table[k] + 1
print(table, total)
for pair in table.items():
    k = pair[0]
    v = pair[1]
    if k == "b":
        continue
    print("item", k, v)
scoped = "outer"
def change(table):
    table["a"] = 100
    table["d"] = 40
    return len(table)
print(change(table), table)
print(scoped)
def make():
    out = {"x": 1}
    out["y"] = 2
    return out
made = make()
made["z"] = 3
print(made)
def value():
    print("value")
    return 7
def key():
    print("key")
    return "k"
order = {}
order[key()] = value()
print(order)
print(order.get(key(), value()))
print(order.get(key()))
print({"a": [1, {"b": (2, 3)}]} == {"a": [1, {"b": (2, 3)}]})
print({"a": [1, {"b": (2, 3)}]} == {"a": [1, {"b": (2, 4)}]})
''',
        '{}\n'
        '{} 0 False {}\n'
        "{'a': 1, 'b': 2}\n"
        "2 True 1 2 {'a': 1, 'b': 2}\n"
        "{'a': 10, 'b': 2, 'c': 3} 10 3\n"
        '10 2 None 99\n'
        '10 [1, 2]\n'
        'None 5 0\n'
        "{'a': 5, 'b': 2, 'c': 3}\n"
        "{'x': 3, 'y': 2} 2\n"
        '5 bool bool str none tuple big\n'
        'pair\n'
        "{True: 'one'} {0: 'false'}\n"
        "{'a': {'b': [1, 2]}, 'c': (3, 4)}\n"
        '{1: [True, None], \'k\': "v\'q"}\n'
        '{\'q\': "a\'b", \'d\': \'c"d\', \'both\': \'a\\\'b"c\', \'n\': \'line\\nbreak\', \'t\': \'tab\\there\', \'s\': \'back\\\\slash\'}\n'
        "{'k': 1} {} 1 0\n"
        '77 77 5 5 4\n'
        "{'xs': [1, 2, 3], 'inner': {'n': 2, 'm': 3}} [1, 2, 3] 2\n"
        '[9, 2, 3, 4] [9, 2, 3, 4]\n'
        '[1, 2, 3] [1, 2, 3]\n'
        'True False True False\n'
        'True\n'
        'True\n'
        'True True\n'
        'True False\n'
        'False True fallback nonempty\n'
        'empty-false\n'
        'nonempty-true\n'
        "{'n': 3} 3\n"
        '3 3 3\n'
        'True False True False\n'
        'key a\n'
        'key b\n'
        'key c\n'
        'value 10\n'
        'value 20\n'
        'value 30\n'
        'pair a 10 2\n'
        'pair b 20 2\n'
        'pair c 30 2\n'
        'True False False\n'
        'iter a 10\n'
        'iter b 20\n'
        'iter c 30\n'
        'total 60\n'
        'control a\n'
        "{'a': 11, 'b': 21, 'c': 31} 60\n"
        'item a 11\n'
        'item c 31\n'
        "4 {'a': 100, 'b': 21, 'c': 31, 'd': 40}\n"
        'outer\n'
        "{'x': 1, 'y': 2, 'z': 3}\n"
        'value\n'
        'key\n'
        "{'k': 7}\n"
        'key\n'
        'value\n'
        '7\n'
        'key\n'
        '7\n'
        'True\n'
        'False\n'
    ),
    'membership.py': (
        r'''# membership operators in/not in across strings, lists, tuples and dicts
print(1 in [1, 2], 3 in [1, 2], 1 not in [1, 2], 3 not in [1, 2])
print(True in [1], 1 in [True], None in [None], "a" in ["a", "b"])
print([1, 2] in [[1, 2], [3]], [1, 2] in [(1, 2)], (1, 2) in [(1, 2)], {"a": 1} in [{"a": 1}, {"a": 2}])
print([] in [[], [1]], [None] in [[None]], {"a": 1} in [{"a": 2}])
print(1 in (1, 2), 3 in (1, 2), 1 not in (1, 2), 3 not in (1, 2))
print(True in (1,), [1] in ([1],), (1, 2) in ((1, 2),), None in (None,))
print("ell" in "hello", "z" in "hello", "hello" in "hello", "hello!" in "hello")
print("" in "hello", "" in "", "a" in "", "aa" in "aaa", "aba" in "ababa")
print("é" in "héllo", "él" in "héllo", "z" in "héllo", "é" not in "hello")
print("a" not in "abc", "z" not in "abc", "" not in "", "abc" not in "ab")
print(1 in [], 1 in (), 1 in {}, "" in "", [] in [])
keys = {"a": 10, "b": 20, 1: "one", ("t", 1): "tuple", None: "none"}
print("a" in keys, "z" in keys, 10 in keys, 1 in keys, True in keys, None in keys, ("t", 1) in keys)
print("a" not in keys, "z" not in keys, True not in keys, ("t", 1) not in keys)
print("a" in keys.keys(), "z" in keys.keys(), 10 in keys.values(), 99 in keys.values())
print(("a", 10) in keys.items(), ("a", 99) in keys.items(), ["a", 10] in keys.items())
print(1 in [1] in [[1]], 1 in [2] in [[2]], 1 not in [2] in [[2]])
print("a" in "abc" in "xabc", "a" in "abc" in "xyz", "a" not in "xyz" in "xyz")
print(not 1 in [1], not 1 in [2], not "a" in "abc", not ("z" in "abc"))
print(1 in [1] and "yes", 1 in [2] or "fallback", 0 in [1] and "bad", 0 in [1] or "fallback")
print(1 in [1] and 2 in [2], 1 in [1] and 2 in [3], 1 in [] or 2 in [2], 1 in [] or 2 in [])
def contains(xs, value):
    return value in xs
print(contains([1, 2, 3], 2), contains((1, 2), 3), contains("abc", "bc"), contains(keys, "a"))
def loud(value):
    print("eval", value)
    return [value]
print(0 in loud(1) == loud(2))
print(1 in loud(1) == loud(2))
count = 0
for x in [1, 2, 3, 4]:
    if x in [2, 4]:
        count = count + x
    if x not in [1, 3]:
        count = count + 10
print(count)
found = []
for k in keys:
    if k in ["a", None]:
        found.append(k)
print(found)
i = 0
while i in [0, 1, 2, 3, 4]:
    i = i + 1
print(i)
''',
        'True False False True\n'
        'True True True True\n'
        'True False True True\n'
        'True True False\n'
        'True False False True\n'
        'True True True True\n'
        'True False True False\n'
        'True True False True True\n'
        'True True False True\n'
        'False True False True\n'
        'False False False True False\n'
        'True False False True True True True\n'
        'False True False False\n'
        'True False True False\n'
        'True False False\n'
        'True False True\n'
        'True False True\n'
        'False True False True\n'
        'yes fallback False fallback\n'
        'True False True False\n'
        'True False True True\n'
        'eval 1\n'
        'False\n'
        'eval 1\n'
        'eval 2\n'
        'False\n'
        '26\n'
        "['a', None]\n"
        '5\n'
    ),
}


ERRORS = {
    "index_positive_oob": ("before\n", r'''xs = [1, 2]
print("before")
print(xs[2])
'''),
    "index_negative_oob": ("", r'''xs = [1, 2]
print(xs[-3])
'''),
    "string_index_oob": ("", r'''s = "ab"
print(s[2])
'''),
    "tuple_index_oob": ("", r'''t = (1,)
print(t[-2])
'''),
    "bad_index_type": ("", r'''xs = [1, 2]
print(xs["a"])
'''),
    "tuple_index_assign": ("", r'''t = (1, 2)
t[0] = 5
print(t)
'''),
    "string_index_assign": ("", r'''s = "ab"
s[0] = "x"
print(s)
'''),
    "append_non_list": ("", r'''x = 5
x.append(1)
'''),
    "append_wrong_arity": ("", r'''xs = []
xs.append()
'''),
    "break_outside_loop": ("", r'''print("before")
break
'''),
    "continue_outside_loop": ("", r'''print("before")
continue
'''),
    'dict_missing_key': ('before\n', r'''d = {"a": 1}
print("before")
print(d["b"])
'''),
    'dict_missing_int_key': ('', r'''d = {1: 2}
print(d[3])
'''),
    'dict_literal_unhashable_key': ('', r'''print({[]: 1})
'''),
    'dict_literal_nested_unhashable_key': ('', r'''print({([],): 1})
'''),
    'dict_read_unhashable_key': ('', r'''d = {}
print(d[[]])
'''),
    'dict_write_unhashable_key': ('', r'''d = {}
d[[]] = 1
'''),
    'dict_get_unhashable_key': ('', r'''d = {}
print(d.get([]))
'''),
    'dict_contains_unhashable_key': ('', r'''print([] in {1: 2})
'''),
    'membership_non_iterable': ('', r'''print(1 in 3)
'''),
    'membership_string_left_type': ('', r'''print(1 in "123")
'''),
    'get_non_dict': ('', r'''print([1].get(0))
'''),
    'keys_non_dict': ('', r'''print([1].keys())
'''),
    'values_non_dict': ('', r'''print("ab".values())
'''),
    'items_non_dict': ('', r'''print((1,).items())
'''),
    'get_zero_args': ('', r'''d = {}
print(d.get())
'''),
    'get_three_args': ('', r'''d = {}
print(d.get(1, 2, 3))
'''),
    'keys_argument': ('', r'''d = {}
print(d.keys(1))
'''),
    'values_argument': ('', r'''d = {}
print(d.values(1))
'''),
    'items_argument': ('', r'''d = {}
print(d.items(1))
'''),
    'dict_changed_size_during_iteration': ('', r'''d = {"a": 1}
for k in d:
    d["b"] = 2
print(d)
'''),
    'dict_changed_size_via_alias': ('', r'''d = {"a": 1, "b": 2}
e = d
for k in d:
    e["c"] = 3
print(d)
'''),
    'dict_constructor_wrong_arity': ('', r'''print(dict(1))
'''),
    'append_on_dict': ('', r'''d = {}
d.append(1)
'''),
}


def find_clang() -> Path | None:
    configured = os.environ.get("X_CLANG")
    if configured and Path(configured).is_file():
        return Path(configured)
    on_path = shutil.which("clang")
    if on_path:
        return Path(on_path)
    if DEFAULT_CLANG.is_file():
        return DEFAULT_CLANG
    return None


class XPythonRuntimeTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        if os.name != "nt":
            raise unittest.SkipTest("the Python runtime native build tests target Windows x86-64")
        if find_clang() is None:
            raise unittest.SkipTest("clang was not found; install LLVM or set X_CLANG")
        cls.temp = tempfile.TemporaryDirectory(prefix="x-python-runtime-")
        cls.work = Path(cls.temp.name)
        cls.exe = cls.work / "py.exe"
        completed = subprocess.run(
            [sys.executable, "-X", "utf8", "-B", "tools/build_native.py",
             "python/run.x", str(cls.exe)],
            cwd=ROOT, capture_output=True, text=True, encoding="utf-8", errors="replace",
        )
        if completed.returncode != 0:
            raise AssertionError(
                f"building python/run.x failed with {completed.returncode}\n"
                f"stdout:\n{completed.stdout[-2000:]}\nstderr:\n{completed.stderr[-2000:]}"
            )
        cls.scripts = {}
        for name, (source, expected) in SCRIPTS.items():
            script = cls.work / name
            script.write_text(source, encoding="utf-8", newline="\n")
            cls.scripts[name] = (script, expected)

    @classmethod
    def tearDownClass(cls) -> None:
        cls.temp.cleanup()

    def run_s0(self, script: Path) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            [sys.executable, "-X", "utf8", "-B", "-m", "bootstrap.s0", "python/run.x", str(script)],
            cwd=ROOT, capture_output=True, text=True, encoding="utf-8", errors="replace",
        )

    def run_core_interpreter(self, script: Path) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            [sys.executable, "-X", "utf8", "-B", "-m", "bootstrap.s0", "compiler/run.x",
             "python/run.x", str(script)],
            cwd=ROOT, capture_output=True, text=True, encoding="utf-8", errors="replace",
        )

    def run_native(self, script: Path) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            [str(self.exe), str(script)],
            cwd=self.work, capture_output=True, text=True, encoding="utf-8", errors="replace",
        )

    def assert_script(self, name: str) -> None:
        script, expected = self.scripts[name]
        for label, run in (
            ("S0", self.run_s0(script)),
            ("Core interpreter", self.run_core_interpreter(script)),
            ("native", self.run_native(script)),
        ):
            self.assertEqual(
                (run.returncode, run.stdout, run.stderr), (0, expected, ""),
                f"{name} under {label}: rc={run.returncode} stdout={run.stdout!r} stderr={run.stderr!r}",
            )

    def test_arithmetic_and_big_integers_match_profile_expectations(self) -> None:
        self.assert_script("arithmetic.py")

    def test_control_flow_truthiness_and_strings_match_profile_expectations(self) -> None:
        self.assert_script("control.py")
        self.assert_script("strings.py")

    def test_precedence_short_circuit_and_print_forms_match_profile_expectations(self) -> None:
        self.assert_script("precedence.py")

    def test_factorial_big_integer_loop_matches_profile_expectations(self) -> None:
        self.assert_script("factorial.py")

    def test_extended_runtime_forms_match_profile_expectations(self) -> None:
        self.assert_script("extras.py")

    def test_functions_returns_and_recursion_match_profile_expectations(self) -> None:
        self.assert_script("functions.py")
        self.assert_script("function_calls.py")

    def test_for_range_loops_match_profile_expectations(self) -> None:
        self.assert_script("for_range.py")

    def test_lists_tuples_indexing_and_repr_match_profile_expectations(self) -> None:
        self.assert_script("containers.py")

    def test_iteration_break_and_continue_match_profile_expectations(self) -> None:
        self.assert_script("iter_control.py")

    def test_dictionaries_indexing_methods_and_repr_match_profile_expectations(self) -> None:
        self.assert_script("dicts.py")

    def test_membership_operators_match_profile_expectations(self) -> None:
        self.assert_script("membership.py")

    def test_container_and_loop_control_errors(self) -> None:
        with tempfile.TemporaryDirectory(prefix="x-python-errors-") as temporary:
            folder = Path(temporary)
            for name, (prefix, source) in ERRORS.items():
                script = folder / f"{name}.py"
                script.write_text(source, encoding="utf-8", newline="\n")
                for label, run in (
                    ("S0", self.run_s0(script)),
                    ("Core interpreter", self.run_core_interpreter(script)),
                    ("native", self.run_native(script)),
                ):
                    self.assertEqual(run.returncode, 1, f"{name} under {label}: rc={run.returncode} stdout={run.stdout!r}")
                    self.assertEqual(run.stderr, "", f"{name} under {label}: stderr={run.stderr!r}")
                    self.assertTrue(run.stdout.startswith(prefix), f"{name} under {label}: stdout={run.stdout!r}")
                    self.assertIn("python: error:", run.stdout, f"{name} under {label}: stdout={run.stdout!r}")

    def test_profile_expectations_match_cpython_312_oracle_when_available(self) -> None:
        configured = os.environ.get("X_PYTHON312")
        oracle = Path(configured) if configured else ROOT / ".recon" / "python312" / "python.exe"
        if not oracle.is_file():
            self.skipTest("independent CPython 3.12 oracle not available; set X_PYTHON312")
        with tempfile.TemporaryDirectory(prefix="x-python-oracle-") as temporary:
            folder = Path(temporary)
            for name, (source, expected) in SCRIPTS.items():
                script = folder / name
                script.write_text(source, encoding="utf-8", newline="\n")
                completed = subprocess.run(
                    [str(oracle), str(script)], cwd=folder, capture_output=True, text=True,
                    encoding="utf-8", errors="replace",
                )
                self.assertEqual((completed.returncode, completed.stdout, completed.stderr),
                                 (0, expected, ""), name)


if __name__ == "__main__":
    unittest.main()
