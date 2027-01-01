	.def	@feat.00;
	.scl	3;
	.type	0;
	.endef
	.globl	@feat.00
@feat.00 = 0
	.file	"int_accum.ll"
	.def	x_fn_parse_5Fi64;
	.scl	2;
	.type	32;
	.endef
	.text
	.globl	x_fn_parse_5Fi64                # -- Begin function x_fn_parse_5Fi64
	.p2align	4
x_fn_parse_5Fi64:                       # @x_fn_parse_5Fi64
.seh_proc x_fn_parse_5Fi64
# %bb.0:                                # %entry
	pushq	%r14
	.seh_pushreg %r14
	pushq	%rsi
	.seh_pushreg %rsi
	pushq	%rdi
	.seh_pushreg %rdi
	pushq	%rbx
	.seh_pushreg %rbx
	subq	$40, %rsp
	.seh_stackalloc 40
	.seh_endprologue
	movq	%rcx, %rsi
	callq	x_str_len_cp
	xorl	%ebx, %ebx
	testq	%rax, %rax
	jle	.LBB0_8
# %bb.1:                                # %bb2.preheader
	leaq	.L.c2(%rip), %rdi
	xorl	%r14d, %r14d
	.p2align	4
.LBB0_3:                                # %bb2
                                        # =>This Inner Loop Header: Depth=1
	imulq	$10, %rbx, %rbx
	jo	.LBB0_6
# %bb.4:                                # %x_l1
                                        #   in Loop: Header=BB0_3 Depth=1
	movq	%rdi, 32(%rsp)
	movl	$5, %r8d
	movl	$35, %r9d
	movq	%rsi, %rcx
	movq	%r14, %rdx
	callq	x_char_at
	movl	$5, %edx
	movl	$31, %r8d
	movq	%rax, %rcx
	movq	%rdi, %r9
	callq	x_ord
	addq	$-48, %rax
	jo	.LBB0_7
# %bb.5:                                # %x_l3
                                        #   in Loop: Header=BB0_3 Depth=1
	addq	%rax, %rbx
	jo	.LBB0_6
# %bb.2:                                # %bb1
                                        #   in Loop: Header=BB0_3 Depth=1
	incq	%r14
	movq	%rsi, %rcx
	callq	x_str_len_cp
	cmpq	%rax, %r14
	jl	.LBB0_3
.LBB0_8:                                # %bb3
	movq	%rbx, %rax
	.seh_startepilogue
	addq	$40, %rsp
	popq	%rbx
	popq	%rdi
	popq	%rsi
	popq	%r14
	.seh_endepilogue
	retq
.LBB0_6:                                # %x_l0
	movq	%rdi, 32(%rsp)
	leaq	.L.c0(%rip), %rcx
	leaq	.L.c1(%rip), %rdx
	movl	$5, %r8d
	movl	$17, %r9d
	callq	x_fault
.LBB0_7:                                # %x_l2
	movq	%rdi, 32(%rsp)
	leaq	.L.c0(%rip), %rcx
	leaq	.L.c1(%rip), %rdx
	movl	$5, %r8d
	movl	$31, %r9d
	callq	x_fault
	int3
	.seh_endproc
                                        # -- End function
	.def	x_fn_main;
	.scl	2;
	.type	32;
	.endef
	.globl	x_fn_main                       # -- Begin function x_fn_main
	.p2align	4
x_fn_main:                              # @x_fn_main
.seh_proc x_fn_main
# %bb.0:                                # %entry
	pushq	%rsi
	.seh_pushreg %rsi
	pushq	%rdi
	.seh_pushreg %rdi
	subq	$40, %rsp
	.seh_stackalloc 40
	.seh_endprologue
	leaq	.L.c2(%rip), %rsi
	xorl	%edi, %edi
	movl	$12, %edx
	movl	$23, %r8d
	xorl	%ecx, %ecx
	movq	%rsi, %r9
	callq	x_arg
	movq	%rax, %rcx
	callq	x_fn_parse_5Fi64
	testq	%rax, %rax
	jle	.LBB1_5
# %bb.1:                                # %bb2.preheader
	movl	$1, %ecx
	xorl	%edi, %edi
	.p2align	4
.LBB1_2:                                # %bb2
                                        # =>This Inner Loop Header: Depth=1
	addq	%rcx, %rdi
	jo	.LBB1_6
# %bb.3:                                # %x_l9
                                        #   in Loop: Header=BB1_2 Depth=1
	incq	%rcx
	jo	.LBB1_7
# %bb.4:                                # %x_l11
                                        #   in Loop: Header=BB1_2 Depth=1
	cmpq	%rax, %rcx
	jle	.LBB1_2
.LBB1_5:                                # %bb3
	movq	%rdi, %rcx
	callq	x_print_i64
	xorl	%eax, %eax
	.seh_startepilogue
	addq	$40, %rsp
	popq	%rdi
	popq	%rsi
	.seh_endepilogue
	retq
.LBB1_6:                                # %x_l8
	movq	%rsi, 32(%rsp)
	leaq	.L.c0(%rip), %rcx
	leaq	.L.c1(%rip), %rdx
	movl	$16, %r8d
	movl	$15, %r9d
	callq	x_fault
.LBB1_7:                                # %x_l10
	movq	%rsi, 32(%rsp)
	leaq	.L.c0(%rip), %rcx
	leaq	.L.c1(%rip), %rdx
	movl	$17, %r8d
	movl	$13, %r9d
	callq	x_fault
	int3
	.seh_endproc
                                        # -- End function
	.def	main;
	.scl	2;
	.type	32;
	.endef
	.globl	main                            # -- Begin function main
	.p2align	4
main:                                   # @main
.seh_proc main
# %bb.0:                                # %entry
	subq	$40, %rsp
	.seh_stackalloc 40
	.seh_endprologue
	callq	x_set_args
	callq	x_fn_main
	xorl	%eax, %eax
	.seh_startepilogue
	addq	$40, %rsp
	.seh_endepilogue
	retq
	.seh_endproc
                                        # -- End function
	.section	.rdata,"dr"
.L.c0:                                  # @.c0
	.asciz	"X-ARITH-OVERFLOW"

.L.c1:                                  # @.c1
	.asciz	"i64 arithmetic overflow"

.L.c2:                                  # @.c2
	.asciz	"benchmarks/perf/int_accum.x"

	.addrsig
