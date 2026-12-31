"""Render the two X design proposals with Pillow and Microsoft YaHei."""

from functools import lru_cache
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

OUT = Path(__file__).resolve().parents[1] / 'docs'
INK, BODY, LINE = '#142B44', '#405770', '#C7D5E1'
BLUE, MINT, OCHRE = '#214FAD', '#00685F', '#8A4B0D'
SKY, FOAM, SAND = '#E7EFFF', '#DDF5EF', '#FFF1DA'
WHITE, PAPER = '#FFFFFF', '#F5F8FC'
TEAL_LIGHT, MINT_LINE, PALE_BLUE = '#9EEBDD', '#B7DED4', '#C9D8E6'
DARK_CARD, DARK_LINE, AMBER_LIGHT = '#1C3852', '#3B586F', '#FFD9A3'


@lru_cache(None)
def font(size, bold):
    return ImageFont.truetype('msyhbd.ttc' if bold else 'msyh.ttc', size)


class Board:
    def __init__(self, height, sheet, title, summary):
        self.image = Image.new('RGB', (1800, height), PAPER)
        self.draw = ImageDraw.Draw(self.image)
        self.box((60, 46, 146, 132), INK, INK)
        self.text(103, 87, sheet, 46, WHITE, True, 'mm')
        self.text(178, 62, title, 46, INK, True, width=1240)
        self.text(180, 119, summary, 26, BODY, width=1360)
        self.text(1740, 62, '设计提案   /   尚未实现', 25, BLUE, True, 'rm')
        self.draw.line((60, 168, 1740, 168), LINE, 2)

    def text(self, x, y, value, size=26, color=BODY, bold=False, anchor='lm', width=None):
        face = font(size, bold)
        if width and self.draw.textlength(value, face) > width:
            raise ValueError(f'Label exceeds {width}px: {value}')
        self.draw.text((x, y), value, fill=color, font=face, anchor=anchor)

    def text_top(self, x, top, value, size=26, color=BODY, bold=False, anchor='lm', width=None):
        """Draw with the top of the glyph box at ``top`` and return its height."""
        face = font(size, bold)
        bounds = face.getbbox(value, anchor=anchor)
        self.text(x, top - bounds[1], value, size, color, bold, anchor, width)
        return bounds[3] - bounds[1]

    def box(self, bounds, fill=WHITE, outline=LINE, width=2):
        self.draw.rounded_rectangle(bounds, 18, fill, fill if outline is None else outline, width)

    def stage(self, bounds, title, *lines, fill=WHITE, color=INK, title_size=30,
              line_size=24, line_color=BODY, outline=None):
        x, y, right, bottom = bounds
        self.box(bounds, fill, (LINE if fill == WHITE else fill) if outline is None else outline)
        max_width = right - x - 30
        center = (x + right) / 2
        title_height = self.height(title, title_size, True, 'mm')
        line_heights = [self.height(line, line_size, False, 'mm') for line in lines]
        gap_title = 12 if lines else 0
        total = title_height + gap_title + sum(line_heights) + 8 * max(0, len(lines) - 1)
        cursor = (y + bottom) / 2 - total / 2
        self.text_top(center, cursor, title, title_size, color, True, 'mm', max_width)
        cursor += title_height + gap_title
        for line, line_height in zip(lines, line_heights):
            self.text_top(center, cursor, line, line_size, line_color, False, 'mm', max_width)
            cursor += line_height + 8

    def height(self, value, size, bold=False, anchor='lm'):
        bounds = font(size, bold).getbbox(value, anchor=anchor)
        return bounds[3] - bounds[1]

    def across(self, left, right, y, label='', color=BLUE, label_size=22):
        self.draw.line((left, y, right - 16, y), color, 4)
        self.draw.polygon([(right - 20, y - 11), (right, y), (right - 20, y + 11)], color)
        if label:
            self.text((left + right) / 2, y - 26, label, label_size, color, True, 'mm', right - left)

    def down(self, x, top, bottom, color=MINT):
        self.draw.line((x, top, x, bottom - 16), color, 4)
        self.draw.polygon([(x - 11, bottom - 20), (x, bottom), (x + 11, bottom - 20)], color)

    def elbow(self, points, color):
        x, y = points[-1]
        self.draw.line([*points[:-1], (x, y - 16)], color, 4, joint='curve')
        self.draw.polygon([(x - 11, y - 20), (x, y), (x + 11, y - 20)], color)


def architecture():
    b = Board(1856, 'A', 'X 编译与原生 Python 执行',
              '两条内建语言路径汇入同一 XIR Core；原始 Python 由 X 编写的运行时原生执行，不嵌入 CPython。')

    # 01: the two built-in compilation paths converge on XIR Core.
    b.text(60, 200, '01   编译路径', 26, BLUE, True)
    b.stage((60, 232, 370, 364), '.x 与外部方言插件', '内建前端解析 .x', '外部方言以插件接入', fill=SKY)
    b.stage((440, 232, 740, 364), 'XIR High', '版本与结构校验', '保留源码区间', fill=SKY, color=BLUE)
    b.stage((800, 232, 1110, 364), 'X 语义检查', '名称、类型、所有权', '效应与检查义务', fill=SKY, color=BLUE)
    b.stage((1180, 232, 1740, 364), '契约、检查义务与诊断', '面向人、编辑器与代理工具',
            fill=WHITE, color=OCHRE, outline=OCHRE, title_size=31, line_size=25)
    b.across(370, 440, 298, '提交', BLUE)
    b.across(740, 800, 298, '检查', BLUE)
    b.across(1110, 1180, 298, '产出', OCHRE)

    b.stage((60, 436, 370, 596), '原始 .py', '未经改写的 Python 程序', '不要求静态类型标注',
            fill=SAND, color=OCHRE, title_size=32)
    b.stage((440, 436, 740, 596), '内建 Python 前端', '解析原始 Python 程序', '不另造静态子集',
            fill=SAND, color=OCHRE, title_size=29)
    b.stage((800, 436, 1110, 596), 'Python 动态操作', 'XIR High 的动态形态', '显式可能的异常边',
            '关联源码区间（span）', fill=SAND, color=OCHRE, title_size=29)
    b.across(370, 440, 516, '解析', OCHRE)
    b.across(740, 800, 516, '构建', OCHRE)
    b.draw.line((1180, 456, 1180, 548), OCHRE, 5)
    b.text(1200, 468, 'Python 值保持动态类型', 26, OCHRE, True, width=520)
    b.text(1200, 506, '前端不把 Python 静态类型化', 24, BODY, width=520)
    b.text(1200, 544, '动态操作不改写为静态类型 X', 24, BODY, width=520)

    b.elbow([(955, 364), (955, 392), (1145, 392), (1145, 668)], BLUE)
    b.text(1050, 411, '检查后降级', 22, BLUE, True, 'mm', 170)
    b.down(955, 596, 668, OCHRE)
    b.text(975, 632, '降级', 22, OCHRE, True)

    b.box((60, 668, 1740, 776), INK, INK)
    b.text(96, 722, 'XIR Core', 36, WHITE, True)
    b.text(277, 722, '可执行共享表示', 26, TEAL_LIGHT, True)
    b.text(1708, 722, '显式求值顺序、运行时检查、资源释放（drop）与调用', 27, WHITE, False, 'rm', 720)

    # 02: the reference interpreter and the native backend both execute via the shared runtime.
    b.text(60, 814, '02   执行引擎', 26, MINT, True)
    b.down(260, 776, 852, MINT)
    b.text(278, 814, '解释执行', 22, MINT, True)
    b.down(565, 776, 852, MINT)
    b.text(583, 814, '原生编译', 22, MINT, True)
    b.stage((60, 852, 380, 980), '参考解释器', '直接执行 XIR Core', '不经过 SSA 与 LLVM', fill=FOAM, color=MINT)
    b.stage((440, 852, 690, 980), 'SSA 优化', '派生优化表示')
    b.stage((750, 852, 1040, 980), 'LLVM IR', 'LLVM 生成目标文件')
    b.stage((1100, 852, 1380, 980), '原生执行', '链接后的原生程序', '机器码直接执行', fill=FOAM, color=MINT)
    b.stage((1440, 852, 1740, 980), '可选后端（非主路径）', 'C 源码 / 直接机器码', '不作为默认路径',
            color=BODY, title_size=24, line_size=22)
    b.across(690, 750, 916, '生成', MINT)
    b.across(1040, 1100, 916, '链接', MINT)

    b.down(220, 980, 1040, MINT)
    b.text(238, 1010, '经共享 X 运行时', 22, MINT, True, width=260)
    b.down(1240, 980, 1040, MINT)
    b.text(1258, 1010, '经共享 X 运行时', 22, MINT, True, width=260)

    # Shared X runtime, with the X-written Python runtime as a first-class subsystem.
    b.box((60, 1040, 1740, 1584), FOAM, MINT_LINE)
    b.text(92, 1090, '共享 X 运行时', 32, MINT, True)
    b.text(1708, 1090, '参考解释器与原生执行共用 · 运行时语义用 X 实现', 25, BODY, False, 'rm', 760)
    b.draw.line((92, 1122, 1708, 1122), MINT_LINE, 2)

    b.stage((92, 1144, 548, 1340), '独立 C ABI', '双向调用：C 调用 X，X 调用 C',
            '生成头文件，供 C 调用方编译', '与 Python C API 兼容面分开', '纯 X 工程也可直接使用',
            fill=WHITE, color=BLUE)
    b.stage((92, 1360, 548, 1564), '纯 X 构建', '不链接、不包含 Python 运行时',
            '不依赖 CPython 解释器', '只使用 X 运行时与独立 C ABI', 'Python 运行时不是默认组成',
            fill=WHITE, color=MINT, title_size=29, outline=MINT_LINE)

    b.box((576, 1144, 1708, 1424), WHITE, MINT)
    b.text(604, 1184, 'X 编写的 Python 运行时', 35, MINT, True, width=1000)
    b.text(604, 1226, 'Python 语义整体由 X 实现；不是 CPython 的桥接层或适配层。', 25, BODY, width=1076)
    feature_rows = (
        (1274, ('Python 对象模型', '引用计数 / 循环 GC', '任意精度整数')),
        (1320, ('描述符与调用协议', '异常与回溯', '导入与扩展加载')),
    )
    for y, labels in feature_rows:
        for x, label in zip((604, 964, 1324), labels):
            b.draw.ellipse((x + 1, y - 4, x + 9, y + 4), fill=MINT)
            b.text(x + 22, y, label, 24, INK, True, width=320)
    b.draw.line((604, 1352, 1680, 1352), LINE, 2)
    label_width = b.draw.textlength('实现边界', font(24, True))
    b.text(604, 1384, '实现边界', 24, MINT, True)
    b.text(604 + label_width + 16, 1384, 'Python 语义实现在 X；宿主仅提供 OS、线程、内存与动态加载原语。',
           26, BODY, width=950)

    b.stage((576, 1442, 1000, 1564), '原生扩展 .pyd / wheel', 'NumPy / PyTorch / Transformers',
            '原生代码，调用 Python C API', fill=SAND, color=OCHRE, title_size=26, line_size=23)
    b.across(1000, 1060, 1503, '加载', OCHRE)
    b.stage((1060, 1442, 1708, 1564), 'CPython 3.12 兼容 ABI 面（由 X 拥有）',
            '首个配置：Python 3.12 / Windows x64 / GIL',
            '运行时提供并加载扩展；不使用 CPython 解释器', fill=WHITE, color=MINT, outline=MINT,
            title_size=27, line_size=24)

    b.box((60, 1614, 1740, 1816), INK, INK)
    b.text(96, 1654, '运行边界：CPython 不在运行路径上', 27, TEAL_LIGHT, True, width=1500)
    b.text(96, 1696, '运行路径中没有 CPython 解释器或运行时；原始 .py 由 X 编写的 Python 运行时直接执行。',
           25, WHITE, width=1608)
    b.text(96, 1734, '允许 NumPy / PyTorch 等原生库：.pyd / wheel 是原生代码，经 X 拥有的兼容 ABI 调用 Python C API。',
           25, WHITE, width=1608)
    b.text(96, 1772, '独立安装的 CPython 只是测试对照（oracle）；兼容 ABI 面由 X 提供，不等于 CPython 运行时。',
           25, WHITE, width=1608)
    return b.image


def bootstrap():
    b = Board(1492, 'B', 'X 编译器的自举与验证',
              '冷启动由 Python 托管的 X0 解释器完成一次；随后只用原生 X 工具链重编同一份编译器源码。')

    ladder = (
        ('S0   X0 解释器', ('Python 托管，仅用于冷启动', '运行用 X 编写的编译器一次', '编译器生成 LLVM IR'), SAND, OCHRE),
        ('S1   首个原生编译器', ('同一份 X 编译器源码', '经固定 LLVM 与链接器构建', '原生可执行，不再需要 S0'), WHITE, INK),
        ('S2   第二代编译器', ('用 S1 编译得到', '同一份 X 编译器源码', '原生运行，不依赖 S0'), SKY, BLUE),
        ('S3   第三代编译器', ('用 S2 编译得到', '同一份 X 编译器源码', '原生运行，不依赖 S0'), SKY, BLUE),
    )
    for i, (title, lines, fill, color) in enumerate(ladder):
        left = 60 + i * 445
        b.stage((left, 232, left + 345, 404), title, *lines, fill=fill, color=color,
                title_size=30, line_size=23)
        if i:
            b.across(left - 100, left, 318, 'LLVM IR' if i == 1 else '构建', BLUE, label_size=21)

    b.box((60, 434, 1740, 530), SAND, '#E8C485')
    b.text(94, 464, 'S0 是冷启动工具，不是 X 的 Python 运行时', 28, OCHRE, True, width=1600)
    b.text(94, 501, '用户 Python 程序不依赖 Python 宿主：它们运行在随 X 发布的、用 X 编写的 Python 运行时上。',
           25, INK, width=1600)

    b.text(60, 566, 'H1   编译器自举：独立重跑与固定点比较', 34, INK, True, width=1200)
    b.text(1740, 566, '固定工具链版本、目标平台与编译选项', 26, BODY, False, 'rm', 500)
    for i, compiler in enumerate(('S2', 'S3')):
        y = 604 + i * 130
        b.box((60, y, 720, y + 116), WHITE, LINE)
        center_y = y + 58
        b.text(94, center_y, compiler, 40, BLUE, True)
        title = f'在空目录{"甲" if i == 0 else "乙"}中重新编译同一份源码'
        title_size, sub_size = 27, 26
        sub = '运行同一套语言与 ABI 测试'
        title_height = b.height(title, title_size, True, 'lm')
        sub_height = b.height(sub, sub_size, False, 'lm')
        gap = 12
        top = center_y - (title_height + gap + sub_height) / 2
        b.text_top(200, top, title, title_size, INK, True, 'lm', width=490)
        b.text_top(200, top + title_height + gap, sub, sub_size, BODY, False, 'lm', width=490)
        b.across(720, 824, center_y, '结果', MINT)

    b.box((824, 604, 1740, 850), FOAM, MINT_LINE)
    title = '比较两次独立运行的结果'
    title_size, row_size = 31, 25
    rows = (
        ('规范化 Core 输出', '逐字节相同'),
        ('所选后端的输出', '逐字节相同'),
        ('语言与 ABI 测试', '两代均通过，结果相同'),
        ('链接后的二进制', '仅当可复现时逐字节比较'),
    )
    title_height = b.height(title, title_size, True, 'lm')
    row_height = b.height('规范化 Core 输出', row_size, True, 'lm')
    gap_title, gap_row = 16, 13
    total = title_height + gap_title + len(rows) * row_height + (len(rows) - 1) * gap_row
    cursor = 604 + (246 - total) / 2
    cursor += b.text_top(860, cursor, title, title_size, MINT, True, 'lm', width=850) + gap_title
    for label, value in rows:
        b.text_top(860, cursor, label, row_size, INK, True, 'lm', width=320)
        b.text_top(1220, cursor, value, row_size, BODY, False, 'lm', width=420)
        cursor += row_height + gap_row

    b.text(60, 886, '两代输出相同只说明这些输入下的输出稳定，不能单独证明编译器正确。', 26, BODY, width=1500)

    b.box((60, 936, 1740, 1356), INK, INK)
    b.text(96, 986, 'H2   日常工具链：无需 Python 种子', 32, WHITE, True, width=900)
    b.text(1704, 986, '固定版本的 LLVM / 链接器仍是受信依赖', 25, PALE_BLUE, False, 'rm', 500)
    dark = dict(fill=DARK_CARD, outline=DARK_LINE)
    b.stage((96, 1028, 480, 1136), '上一代原生 X 工具链', '已经构建好的本机工具',
            color=WHITE, line_color=PALE_BLUE, title_size=26, line_size=23, **dark)
    b.stage((548, 1028, 1100, 1136), '构建 · 检查 · 格式化 · 测试', '作用于纯 X 工程与编译器源码',
            color=WHITE, line_color=PALE_BLUE, title_size=26, line_size=23, **dark)
    b.stage((1170, 1028, 1704, 1136), '重建 X 编译器', '不经过 S0，也不使用 Python 种子',
            color=TEAL_LIGHT, line_color=PALE_BLUE, title_size=26, line_size=23, **dark)
    b.across(480, 548, 1082, '驱动', TEAL_LIGHT, label_size=21)
    b.across(1100, 1170, 1082, '重建', TEAL_LIGHT, label_size=21)
    b.draw.line((96, 1158, 1704, 1158), DARK_LINE, 2)

    b.stage((96, 1178, 600, 1282), '原始 Python 程序', '代码不改写，无需安装 CPython',
            color=AMBER_LIGHT, line_color=PALE_BLUE, title_size=26, line_size=23, **dark)
    b.stage((668, 1178, 1704, 1282), '随 X 发布的 Python 运行时（用 X 编写）',
            '直接执行原始 Python 程序；产品路径中没有 CPython 解释器或运行时',
            color=TEAL_LIGHT, line_color=PALE_BLUE, title_size=26, line_size=23, **dark)
    b.across(600, 668, 1230, '运行', AMBER_LIGHT, label_size=21)
    b.text(96, 1318, '固定版本（pinned）的 LLVM 与链接器仍是受信依赖；自举不要求 C 源码后端，直接生成机器码是独立的可选目标。',
           24, TEAL_LIGHT, width=1608)

    b.box((60, 1380, 1740, 1452), SKY, SKY)
    b.text(94, 1416, '边界', 25, BLUE, True)
    b.text(168, 1416, '独立安装的 CPython 仅作测试对照（oracle）；冷启动 S0 的宿主 Python 只是引导工具，两者都不是产品运行时。',
           25, INK, width=1540)
    return b.image


if __name__ == '__main__':
    OUT.mkdir(exist_ok=True)
    for render in (architecture, bootstrap):
        image = render()
        path = OUT / f'{render.__name__}.png'
        image.save(path)
        print(path, image.size)
