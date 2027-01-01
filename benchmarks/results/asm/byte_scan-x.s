	.def	@feat.00;
	.scl	3;
	.type	0;
	.endef
	.globl	@feat.00
@feat.00 = 0
	.file	"byte_scan.ll"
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
	pushq	%r15
	.seh_pushreg %r15
	pushq	%r14
	.seh_pushreg %r14
	pushq	%r12
	.seh_pushreg %r12
	pushq	%rsi
	.seh_pushreg %rsi
	pushq	%rdi
	.seh_pushreg %rdi
	pushq	%rbx
	.seh_pushreg %rbx
	subq	$120, %rsp
	.seh_stackalloc 120
	.seh_endprologue
	callq	x_set_args
	leaq	.L.c2(%rip), %rsi
	xorl	%r14d, %r14d
	movl	$12, %edx
	movl	$28, %r8d
	xorl	%ecx, %ecx
	movq	%rsi, %r9
	callq	x_arg
	movq	%rax, %rdi
	movq	%rax, %rcx
	callq	x_str_len_cp
	testq	%rax, %rax
	jle	.LBB0_9
# %bb.1:                                # %bb2.i.i.preheader
	xorl	%r14d, %r14d
	xorl	%ebx, %ebx
	.p2align	4
.LBB0_3:                                # %bb2.i.i
                                        # =>This Inner Loop Header: Depth=1
	imulq	$10, %r14, %r14
	jo	.LBB0_6
# %bb.4:                                # %x_l1.i.i
                                        #   in Loop: Header=BB0_3 Depth=1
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
	jo	.LBB0_21
# %bb.5:                                # %x_l3.i.i
                                        #   in Loop: Header=BB0_3 Depth=1
	addq	%rax, %r14
	jo	.LBB0_6
# %bb.2:                                # %bb1.i.i
                                        #   in Loop: Header=BB0_3 Depth=1
	incq	%rbx
	movq	%rdi, %rcx
	callq	x_str_len_cp
	cmpq	%rax, %rbx
	jl	.LBB0_3
.LBB0_9:                                # %x_fn_parse_5Fi64.exit.i
	leaq	88(%rsp), %rax
	movl	$6, 48(%rsp)
	movq	%rax, 56(%rsp)
	movq	$0, 64(%rsp)
	movq	$4, 72(%rsp)
	movl	$256, %r15d                     # imm = 0x100
	movl	$11, %edi
	movabsq	$367465021388636487, %r12       # imm = 0x5197F7D73404147
	leaq	48(%rsp), %rbx
	.p2align	4
.LBB0_10:                               # %x_l16.i
                                        # =>This Inner Loop Header: Depth=1
	movq	%rdi, %rax
	mulq	%r12
	movq	%rdi, %rax
	subq	%rdx, %rax
	shrq	%rax
	addq	%rdx, %rax
	shrq	$7, %rax
	imulq	$251, %rax, %rax
	movq	%rdi, %rdx
	subq	%rax, %rdx
	movq	%rbx, %rcx
	callq	x_i64_array_push
	addq	$37, %rdi
	decq	%r15
	jne	.LBB0_10
# %bb.7:                                # %bb4.preheader.i
	testq	%r14, %r14
	jle	.LBB0_8
# %bb.11:                               # %bb7.preheader.lr.ph.i
	movq	56(%rsp), %rax
	movq	64(%rsp), %rdx
	xorl	%ecx, %ecx
	xorl	%r8d, %r8d
	jmp	.LBB0_12
	.p2align	4
.LBB0_19:                               # %x_l27.i
                                        #   in Loop: Header=BB0_12 Depth=1
	incq	%r8
	cmpq	%r14, %r8
	je	.LBB0_20
.LBB0_12:                               # %bb7.preheader.i
                                        # =>This Loop Header: Depth=1
                                        #     Child Loop BB0_13 Depth 2
	xorl	%r9d, %r9d
	jmp	.LBB0_13
	.p2align	4
.LBB0_17:                               # %bb11.i
                                        #   in Loop: Header=BB0_13 Depth=2
	subq	%r10, %rcx
	jo	.LBB0_23
.LBB0_18:                               # %x_l33.i
                                        #   in Loop: Header=BB0_13 Depth=2
	incq	%r9
	cmpq	$256, %r9                       # imm = 0x100
	je	.LBB0_19
.LBB0_13:                               # %bb8.i
                                        #   Parent Loop BB0_12 Depth=1
                                        # =>  This Inner Loop Header: Depth=2
	cmpq	%r9, %rdx
	je	.LBB0_22
# %bb.14:                               # %x_l20.i
                                        #   in Loop: Header=BB0_13 Depth=2
	movq	(%rax,%r9,8), %r10
	testb	$1, %r10b
	jne	.LBB0_17
# %bb.15:                               # %bb10.i
                                        #   in Loop: Header=BB0_13 Depth=2
	addq	%r10, %rcx
	jno	.LBB0_18
# %bb.16:                               # %x_l28.i
	movq	%rsi, 32(%rsp)
	leaq	.L.c0(%rip), %rcx
	leaq	.L.c1(%rip), %rdx
	movl	$26, %r8d
	movl	$25, %r9d
	callq	x_fault
.LBB0_8:
	xorl	%ecx, %ecx
.LBB0_20:                               # %x_fn_main.exit
	callq	x_print_i64
	xorl	%eax, %eax
	.seh_startepilogue
	addq	$120, %rsp
	popq	%rbx
	popq	%rdi
	popq	%rsi
	popq	%r12
	popq	%r14
	popq	%r15
	.seh_endepilogue
	retq
.LBB0_22:                               # %x_l19.i
	movq	%rsi, 32(%rsp)
	leaq	.L.c5(%rip), %rcx
	leaq	.L.c6(%rip), %rdx
	movl	$24, %r8d
	movl	$21, %r9d
	callq	x_fault
.LBB0_23:                               # %x_l30.i
	movq	%rsi, 32(%rsp)
	leaq	.L.c0(%rip), %rcx
	leaq	.L.c1(%rip), %rdx
	movl	$28, %r8d
	movl	$25, %r9d
	callq	x_fault
.LBB0_6:                                # %x_l0.i.i
	movq	%rsi, 32(%rsp)
	leaq	.L.c0(%rip), %rcx
	leaq	.L.c1(%rip), %rdx
	movl	$5, %r8d
	movl	$17, %r9d
	callq	x_fault
.LBB0_21:                               # %x_l2.i.i
	movq	%rsi, 32(%rsp)
	leaq	.L.c0(%rip), %rcx
	leaq	.L.c1(%rip), %rdx
	movl	$5, %r8d
	movl	$31, %r9d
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
	.asciz	"benchmarks/perf/byte_scan.x"

.L.c5:                                  # @.c5
	.asciz	"X-INDEX-BOUNDS"

.L.c6:                                  # @.c6
	.asciz	"array index is out of range"

	.addrsig
