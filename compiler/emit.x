import loader
import checker
import lowering
import verify
import llvm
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

fn emit_checked(path: str, checked: ProgramNode, out_path: str) i64 {
    let core_program = lower(checked)
    return match verify(core_program) {
        VerifyResult.Invalid(issue) => print_verify_issue(path, issue),
        VerifyResult.Valid => write_ir(out_path, core_program)
    }
}

fn write_ir(out_path: str, program: CoreProgram) i64 {
    write_file(out_path, emit_llvm(program))
    return 0
}

fn emit_file(path: str, out_path: str) i64 {
    return match load(path) {
        LoadResult.Failed(issue) => print_load_issue(path, issue),
        LoadResult.Loaded(program) => match check(program) {
            CheckResult.Failed(issue) => print_check_issue(path, issue),
            CheckResult.Checked(checked) => emit_checked(path, checked, out_path)
        }
    }
}

fn main() i64 {
    if argc() < 2 {
        print("usage: emit.x FILE OUT.ll")
        return 2
    }
    return emit_file(arg(0), arg(1))
}
