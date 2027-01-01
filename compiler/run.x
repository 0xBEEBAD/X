import loader
import checker
import lowering
import verify
import interpreter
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

fn print_run_fault(path: str, fault: RunFault) i64 {
    var source = fault.source
    if source == "" {
        source = path
    }
    print(source + ":" + int_to_str(fault.line) + ":" + int_to_str(fault.column)
          + ": error[" + fault.code + "]: " + fault.message)
    return 1
}

fn collect_args() [str] {
    let arguments: [str] = []
    var i = 1
    while i < argc() {
        push(arguments, arg(i))
        i = i + 1
    }
    return arguments
}

fn run_checked(path: str, checked: ProgramNode, arguments: [str]) i64 {
    let core_program = lower(checked)
    return match verify(core_program) {
        VerifyResult.Invalid(issue) => print_verify_issue(path, issue),
        VerifyResult.Valid => match execute(core_program, arguments) {
            RunOutcome.Exited(code) => code,
            RunOutcome.Faulted(fault) => print_run_fault(path, fault)
        }
    }
}

fn run_file(path: str) i64 {
    let arguments = collect_args()
    return match load(path) {
        LoadResult.Failed(issue) => print_load_issue(path, issue),
        LoadResult.Loaded(program) => match check(program) {
            CheckResult.Failed(issue) => print_check_issue(path, issue),
            CheckResult.Checked(checked) => run_checked(path, checked, arguments)
        }
    }
}

fn main() i64 {
    if argc() < 1 {
        print("usage: run.x FILE [ARGS...]")
        return 2
    }
    return run_file(arg(0))
}
