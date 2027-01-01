	.def	@feat.00;
	.scl	3;
	.type	0;
	.endef
	.globl	@feat.00
@feat.00 = 0
	.file	"int_accum.ll"
	.def	main;
	.scl	2;
	.type	32;
	.endef
	.text
	.globl	main                            # -- Begin function main
	.p2align	4
main:                                   # @main
.seh_proc main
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
	callq	x_set_args
	leaq	.L.c2(%rip), %rsi
	xorl	%ebx, %ebx
	movl	$12, %edx
	movl	$23, %r8d
	xorl	%ecx, %ecx
	movq	%rsi, %r9
	callq	x_arg
	movq	%rax, %rdi
	movq	%rax, %rcx
	callq	x_str_len_cp
	testq	%rax, %rax
	jle	.LBB0_13
# %bb.1:                                # %bb2.i.i.preheader
	xorl	%ebx, %ebx
	xorl	%r14d, %r14d
	.p2align	4
.LBB0_2:                                # %bb2.i.i
                                        # =>This Inner Loop Header: Depth=1
	imulq	$10, %r14, %r14
	jo	.LBB0_3
# %bb.7:                                # %x_l1.i.i
                                        #   in Loop: Header=BB0_2 Depth=1
	movq	%rsi, 32(%rsp)
	movl	$5, %r8d
	movl	$35, %r9d
	movq	%rdi, %rcx
	movq	%rbx, %rdx
	callq	x_char_at
	movl	$5, %edx
	movl	$31, %r8d
	movq	%rax, %rcx
	movq	%rsi, %r9
	callq	x_ord
	addq	$-48, %rax
	jo	.LBB0_14
# %bb.8:                                # %x_l3.i.i
                                        #   in Loop: Header=BB0_2 Depth=1
	addq	%rax, %r14
	jo	.LBB0_3
# %bb.4:                                # %bb1.i.i
                                        #   in Loop: Header=BB0_2 Depth=1
	incq	%rbx
	movq	%rdi, %rcx
	callq	x_str_len_cp
	cmpq	%rax, %rbx
	jl	.LBB0_2
# %bb.5:                                # %bb1.i.preheader
	testq	%r14, %r14
	jle	.LBB0_6
# %bb.9:                                # %bb2.i.preheader
	movl	$1, %eax
	xorl	%ebx, %ebx
	.p2align	4
.LBB0_10:                               # %bb2.i
                                        # =>This Inner Loop Header: Depth=1
	addq	%rax, %rbx
	jo	.LBB0_15
# %bb.11:                               # %x_l9.i
                                        #   in Loop: Header=BB0_10 Depth=1
	incq	%rax
	jo	.LBB0_16
# %bb.12:                               # %x_l11.i
                                        #   in Loop: Header=BB0_10 Depth=1
	cmpq	%r14, %rax
	jle	.LBB0_10
	jmp	.LBB0_13
.LBB0_6:
	xorl	%ebx, %ebx
.LBB0_13:                               # %x_fn_main.exit
	movq	%rbx, %rcx
	callq	x_print_i64
	xorl	%eax, %eax
	.seh_startepilogue
	addq	$40, %rsp
	popq	%rbx
	popq	%rdi
	popq	%rsi
	popq	%r14
	.seh_endepilogue
	retq
.LBB0_3:                                # %x_l0.i.i
	movq	%rsi, 32(%rsp)
	leaq	.L.c0(%rip), %rcx
	leaq	.L.c1(%rip), %rdx
	movl	$5, %r8d
	movl	$17, %r9d
	callq	x_fault
.LBB0_14:                               # %x_l2.i.i
	movq	%rsi, 32(%rsp)
	leaq	.L.c0(%rip), %rcx
	leaq	.L.c1(%rip), %rdx
	movl	$5, %r8d
	movl	$31, %r9d
	callq	x_fault
.LBB0_15:                               # %x_l8.i
	movq	%rsi, 32(%rsp)
	leaq	.L.c0(%rip), %rcx
	leaq	.L.c1(%rip), %rdx
	movl	$16, %r8d
	movl	$15, %r9d
	callq	x_fault
.LBB0_16:                               # %x_l10.i
	movq	%rsi, 32(%rsp)
	leaq	.L.c0(%rip), %rcx
	leaq	.L.c1(%rip), %rdx
	movl	$17, %r8d
	movl	$13, %r9d
	callq	x_fault
	int3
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
