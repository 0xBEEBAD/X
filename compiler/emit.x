import loader
import checker
import lowering
import verify
import llvm
import c_abi
import syntax
import core

fn print_load_issue(path: str, issue: LoadIssue) i64 {
    var source = issue.source
    if source == "" {
        source = path
    }
    print(source + ":" + int_to_str(issue.line) + ":" + int_to_str(issue.column)
          + ": error[" + issue.code + "]: " + issue.message)
    return 2
}

fn print_check_issue(path: str, issue: CheckIssue) i64 {
    var source = issue.source
    if source == "" {
        source = path
    }
    print(source + ":" + int_to_str(issue.line) + ":" + int_to_str(issue.column)
          + ": error[" + issue.code + "]: " + issue.message)
    return 2
}

fn print_verify_issue(path: str, issue: VerifyIssue) i64 {
    let origin = issue.origin
    var source = origin.source
    if source == "" {
        source = path
    }
    print(source + ":" + int_to_str(origin.line) + ":" + int_to_str(origin.column)
          + ": error[" + issue.code + "]: " + issue.message)
    return 2
}

fn emit_checked(path: str, checked: ProgramNode, out_path: str, core_path: str, header_path: str) i64 {
    let core_program = lower(checked)
    return match verify(core_program) {
        VerifyResult.Invalid(issue) => print_verify_issue(path, issue),
        VerifyResult.Valid => write_outputs(out_path, core_path, header_path, core_program)
    }
}

fn write_outputs(out_path: str, core_path: str, header_path: str, program: CoreProgram) i64 {
    write_file(out_path, emit_llvm(program))
    if core_path != "" {
        write_file(core_path, render_core(program))
    }
    if header_path != "" {
        write_file(header_path, render_header(program))
    }
    return 0
}

fn emit_file(path: str, out_path: str, core_path: str, header_path: str) i64 {
    return match load(path) {
        LoadResult.Failed(issue) => print_load_issue(path, issue),
        LoadResult.Loaded(program) => match check(program) {
            CheckResult.Failed(issue) => print_check_issue(path, issue),
            CheckResult.Checked(checked) => emit_checked(path, checked, out_path, core_path, header_path)
        }
    }
}

fn main() i64 {
    if argc() < 2 {
        print("usage: emit.x FILE OUT.ll [OUT.core] [OUT.hdr]")
        return 2
    }
    var core_path = ""
    if argc() >= 3 {
        core_path = arg(2)
    }
    var header_path = ""
    if argc() >= 4 {
        header_path = arg(3)
    }
    return emit_file(arg(0), arg(1), core_path, header_path)
}
