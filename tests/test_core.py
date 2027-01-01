from __future__ import annotations

import io
import shutil
import tempfile
import unittest
from pathlib import Path

from bootstrap.s0.checker import check as check_reference
from bootstrap.s0.loader import load
from bootstrap.s0.runtime import Interpreter


ROOT = Path(__file__).resolve().parents[1]


DRIVER = r'''import core
import verify
import interpreter

fn origin_at(line: i64) CoreOrigin {
    return CoreOrigin(start: 0, end: 0, line: line, column: 1, source: "hand")
}

fn int_instr(dest: i64, value: i64, line: i64) CoreInstr {
    return CoreInstr(dest: dest, op: CoreOp.ConstInt(value), origin: origin_at(line))
}

fn str_instr(dest: i64, text: str, line: i64) CoreInstr {
    return CoreInstr(dest: dest, op: CoreOp.ConstStr(text), origin: origin_at(line))
}

fn good_main() CoreFunction {
    return CoreFunction(
        name: "main", params: [], return_type: CoreType.IntType,
        slots: [CoreType.IntType],
        blocks: [CoreBlock(
            label: 0, instructions: [int_instr(0, 42, 2)],
            terminator: CoreTerminator.ReturnValue(0), origin: origin_at(1)
        )],
        origin: origin_at(1), exported: false, external: false
    )
}

fn good_program() CoreProgram {
    return CoreProgram(schema: 1, records: [], enums: [], functions: [good_main()])
}

fn loop_program() CoreProgram {
    let slots = [
        CoreType.IntType,
        CoreType.IntType,
        CoreType.BoolType,
        CoreType.IntType,
        CoreType.IntType,
        CoreType.VoidType
    ]
    let blocks = [
        CoreBlock(
            label: 0,
            instructions: [int_instr(0, 0, 2), int_instr(1, 1, 3), int_instr(3, 11, 4), int_instr(4, 1, 5)],
            terminator: CoreTerminator.Jump(1), origin: origin_at(1)
        ),
        CoreBlock(
            label: 1,
            instructions: [CoreInstr(dest: 2, op: CoreOp.LtInt(1, 3), origin: origin_at(8))],
            terminator: CoreTerminator.Branch(2, 2, 3), origin: origin_at(7)
        ),
        CoreBlock(
            label: 2,
            instructions: [
                CoreInstr(dest: 0, op: CoreOp.AddInt(0, 1), origin: origin_at(10)),
                CoreInstr(dest: 1, op: CoreOp.AddInt(1, 4), origin: origin_at(11))
            ],
            terminator: CoreTerminator.Jump(1), origin: origin_at(9)
        ),
        CoreBlock(
            label: 3,
            instructions: [CoreInstr(dest: 5, op: CoreOp.Print(0), origin: origin_at(13))],
            terminator: CoreTerminator.ReturnValue(0), origin: origin_at(12)
        )
    ]
    return CoreProgram(
        schema: 1, records: [], enums: [],
        functions: [CoreFunction(
            name: "main", params: [], return_type: CoreType.IntType,
            slots: slots, blocks: blocks, origin: origin_at(1), exported: false, external: false
        )]
    )
}

fn overflow_program() CoreProgram {
    return CoreProgram(
        schema: 1, records: [], enums: [],
        functions: [CoreFunction(
            name: "main", params: [], return_type: CoreType.IntType,
            slots: [CoreType.IntType, CoreType.IntType, CoreType.IntType],
            blocks: [CoreBlock(
                label: 0,
                instructions: [
                    int_instr(0, 9223372036854775807, 2),
                    int_instr(1, 1, 3),
                    CoreInstr(dest: 2, op: CoreOp.AddInt(0, 1), origin: origin_at(4))
                ],
                terminator: CoreTerminator.ReturnValue(0), origin: origin_at(1)
            )],
            origin: origin_at(1), exported: false, external: false
        )]
    )
}

fn divzero_program() CoreProgram {
    return CoreProgram(
        schema: 1, records: [], enums: [],
        functions: [CoreFunction(
            name: "main", params: [], return_type: CoreType.IntType,
            slots: [CoreType.IntType, CoreType.IntType, CoreType.IntType],
            blocks: [CoreBlock(
                label: 0,
                instructions: [
                    int_instr(0, 1, 2),
                    int_instr(1, 0, 3),
                    CoreInstr(dest: 2, op: CoreOp.DivInt(0, 1), origin: origin_at(4))
                ],
                terminator: CoreTerminator.ReturnValue(0), origin: origin_at(1)
            )],
            origin: origin_at(1), exported: false, external: false
        )]
    )
}

fn contract_program() CoreProgram {
    return CoreProgram(
        schema: 1, records: [], enums: [],
        functions: [CoreFunction(
            name: "main", params: [], return_type: CoreType.IntType,
            slots: [CoreType.BoolType, CoreType.VoidType, CoreType.IntType],
            blocks: [CoreBlock(
                label: 0,
                instructions: [
                    CoreInstr(dest: 0, op: CoreOp.ConstBool(false), origin: origin_at(2)),
                    CoreInstr(dest: 1, op: CoreOp.Require(0, "main"), origin: origin_at(3)),
                    int_instr(2, 1, 4)
                ],
                terminator: CoreTerminator.ReturnValue(2), origin: origin_at(1)
            )],
            origin: origin_at(1), exported: false, external: false
        )]
    )
}

fn schema_program() CoreProgram {
    return CoreProgram(schema: 2, records: [], enums: [], functions: [good_main()])
}

fn bad_return_program() CoreProgram {
    return CoreProgram(
        schema: 1, records: [], enums: [],
        functions: [CoreFunction(
            name: "main", params: [], return_type: CoreType.IntType,
            slots: [CoreType.IntType],
            blocks: [CoreBlock(
                label: 0, instructions: [int_instr(0, 1, 2)],
                terminator: CoreTerminator.ReturnVoid, origin: origin_at(1)
            )],
            origin: origin_at(1), exported: false, external: false
        )]
    )
}

fn bad_const_program() CoreProgram {
    return CoreProgram(
        schema: 1, records: [], enums: [],
        functions: [CoreFunction(
            name: "main", params: [], return_type: CoreType.IntType,
            slots: [CoreType.IntType],
            blocks: [CoreBlock(
                label: 0, instructions: [str_instr(0, "text", 2)],
                terminator: CoreTerminator.ReturnValue(0), origin: origin_at(1)
            )],
            origin: origin_at(1), exported: false, external: false
        )]
    )
}

fn bad_branch_program() CoreProgram {
    return CoreProgram(
        schema: 1, records: [], enums: [],
        functions: [CoreFunction(
            name: "main", params: [], return_type: CoreType.IntType,
            slots: [CoreType.IntType],
            blocks: [CoreBlock(
                label: 0, instructions: [int_instr(0, 1, 2)],
                terminator: CoreTerminator.Branch(0, 0, 0), origin: origin_at(1)
            )],
            origin: origin_at(1), exported: false, external: false
        )]
    )
}

fn bad_jump_program() CoreProgram {
    return CoreProgram(
        schema: 1, records: [], enums: [],
        functions: [CoreFunction(
            name: "main", params: [], return_type: CoreType.IntType,
            slots: [CoreType.IntType],
            blocks: [CoreBlock(
                label: 0, instructions: [],
                terminator: CoreTerminator.Jump(9), origin: origin_at(1)
            )],
            origin: origin_at(1), exported: false, external: false
        )]
    )
}

fn bad_open_program() CoreProgram {
    return CoreProgram(
        schema: 1, records: [], enums: [],
        functions: [CoreFunction(
            name: "main", params: [], return_type: CoreType.IntType,
            slots: [CoreType.IntType],
            blocks: [CoreBlock(
                label: 0, instructions: [],
                terminator: CoreTerminator.Open, origin: origin_at(1)
            )],
            origin: origin_at(1), exported: false, external: false
        )]
    )
}

fn bad_slot_program() CoreProgram {
    return CoreProgram(
        schema: 1, records: [], enums: [],
        functions: [CoreFunction(
            name: "main", params: [], return_type: CoreType.IntType,
            slots: [CoreType.IntType],
            blocks: [CoreBlock(
                label: 0,
                instructions: [CoreInstr(dest: 3, op: CoreOp.ConstInt(1), origin: origin_at(2))],
                terminator: CoreTerminator.ReturnValue(0), origin: origin_at(1)
            )],
            origin: origin_at(1), exported: false, external: false
        )]
    )
}

fn report_exit(code: i64) i64 {
    print("exit " + int_to_str(code))
    return 0
}

fn report_fault(fault: RunFault) i64 {
    print("fault " + fault.code + " " + fault.source + ":" + int_to_str(fault.line)
          + ":" + int_to_str(fault.column) + " " + fault.message)
    return 0
}

fn report_invalid(issue: VerifyIssue) i64 {
    print("invalid " + issue.code + " " + issue.message)
    return 0
}

fn report(program: CoreProgram) i64 {
    return match verify(program) {
        VerifyResult.Invalid(issue) => report_invalid(issue),
        VerifyResult.Valid => match execute(program, []) {
            RunOutcome.Exited(code) => report_exit(code),
            RunOutcome.Faulted(fault) => report_fault(fault)
        }
    }
}

fn main() i64 {
    print(render_core(good_program()))
    report(good_program())
    report(loop_program())
    report(overflow_program())
    report(divzero_program())
    report(contract_program())
    report(schema_program())
    report(bad_return_program())
    report(bad_const_program())
    report(bad_branch_program())
    report(bad_jump_program())
    report(bad_open_program())
    report(bad_slot_program())
    return 0
}
'''


EXPECTED = (
    "(core 1 (fn main (params) (result i64) (slots i64) "
    "(block 0 (instr 0 (const-int 42) @2:1) (return 0) @1:1) @1:1))\n"
    "exit 42\n"
    "55\n"
    "exit 55\n"
    "fault X-ARITH-OVERFLOW hand:4:1 i64 arithmetic overflow\n"
    "fault X-ARITH-DIV-ZERO hand:4:1 division by zero\n"
    "fault X-CONTRACT-REQUIRES hand:3:1 precondition failed in main\n"
    "invalid X-CORE-SCHEMA Core schema 2 is not supported (expected 1)\n"
    "invalid X-CORE-TYPE return void in function main: expected void, found i64\n"
    "invalid X-CORE-TYPE const-str result in slot 0: expected str, found i64\n"
    "invalid X-CORE-TYPE branch condition: expected bool, found i64\n"
    "invalid X-CORE-LABEL jump target: block label 9 is out of range (function main has 1 block)\n"
    "invalid X-CORE-BLOCK block 0 has no terminator\n"
    "invalid X-CORE-SLOT const-int destination slot 3 is out of range (function main has 1 slot)\n"
)


class XCoreTests(unittest.TestCase):
    def test_hand_authored_core_verifies_and_executes(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            folder = Path(temporary)
            for name in ["core.x", "verify.x", "interpreter.x"]:
                shutil.copyfile(ROOT / "compiler" / name, folder / name)
            driver = folder / "driver.x"
            driver.write_text(DRIVER, encoding="utf-8", newline="")
            program = load(driver)
            check_reference(program)
            output = io.StringIO()
            code = Interpreter(program, (), folder, output).run()
        self.assertEqual(code, 0, output.getvalue())
        self.assertEqual(output.getvalue(), EXPECTED)


if __name__ == "__main__":
    unittest.main()
