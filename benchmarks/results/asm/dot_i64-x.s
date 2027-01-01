	.def	@feat.00;
	.scl	3;
	.type	0;
	.endef
	.globl	@feat.00
@feat.00 = 0
	.file	"dot_i64.ll"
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
	pushq	%r13
	.seh_pushreg %r13
	pushq	%r12
	.seh_pushreg %r12
	pushq	%rsi
	.seh_pushreg %rsi
	pushq	%rdi
	.seh_pushreg %rdi
	pushq	%rbp
	.seh_pushreg %rbp
	pushq	%rbx
	.seh_pushreg %rbx
	subq	$184, %rsp
	.seh_stackalloc 184
	.seh_endprologue
	callq	x_set_args
	leaq	.L.c2(%rip), %rsi
	xorl	%r13d, %r13d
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
	xorl	%r13d, %r13d
	xorl	%ebx, %ebx
	.p2align	4
.LBB0_3:                                # %bb2.i.i
                                        # =>This Inner Loop Header: Depth=1
	imulq	$10, %r13, %r13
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
	jo	.LBB0_20
# %bb.5:                                # %x_l3.i.i
                                        #   in Loop: Header=BB0_3 Depth=1
	addq	%rax, %r13
	jo	.LBB0_6
# %bb.2:                                # %bb1.i.i
                                        #   in Loop: Header=BB0_3 Depth=1
	incq	%rbx
	movq	%rdi, %rcx
	callq	x_str_len_cp
	cmpq	%rax, %rbx
	jl	.LBB0_3
.LBB0_9:                                # %x_fn_parse_5Fi64.exit.i
	leaq	152(%rsp), %rax
	movl	$6, 112(%rsp)
	movq	%rax, 120(%rsp)
	movq	$0, 128(%rsp)
	movq	$4, 136(%rsp)
	leaq	80(%rsp), %rax
	movl	$6, 40(%rsp)
	movq	%rax, 48(%rsp)
	movq	$0, 56(%rsp)
	movq	$4, 64(%rsp)
	movl	$1024, %ebp                     # imm = 0x400
	movl	$3, %edi
	movl	$7, %ebx
	movabsq	$-1085102592571150095, %rsi     # imm = 0xF0F0F0F0F0F0F0F1
	leaq	112(%rsp), %r14
	leaq	40(%rsp), %r15
	.p2align	4
.LBB0_10:                               # %x_l16.i
                                        # =>This Inner Loop Header: Depth=1
	movq	%rdi, %rax
	movabsq	$-2912643801112034465, %rcx     # imm = 0xD79435E50D79435F
	mulq	%rcx
	shrq	$4, %rdx
	leaq	(%rdx,%rdx,8), %rax
	leaq	(%rdx,%rax,2), %rcx
	movq	%rdi, %r12
	movq	%rbx, %rax
	mulq	%rsi
	subq	%rcx, %r12
	movq	%rdx, %rax
	andq	$-16, %rax
	shrq	$4, %rdx
	addq	%rax, %rdx
	movq	%rbx, %rax
	subq	%rdx, %rax
	movq	%r14, %rcx
	movq	%rax, %rdx
	callq	x_i64_array_push
	movq	%r15, %rcx
	movq	%r12, %rdx
	callq	x_i64_array_push
	addq	$29, %rdi
	addq	$13, %rbx
	decq	%rbp
	jne	.LBB0_10
# %bb.7:                                # %bb4.preheader.i
	testq	%r13, %r13
	jle	.LBB0_8
# %bb.11:                               # %bb7.preheader.lr.ph.i
	movq	120(%rsp), %rax
	movq	128(%rsp), %rdx
	movq	48(%rsp), %r8
	movq	56(%rsp), %r9
	xorl	%ecx, %ecx
	xorl	%r10d, %r10d
	jmp	.LBB0_12
	.p2align	4
.LBB0_18:                               # %x_l39.i
                                        #   in Loop: Header=BB0_12 Depth=1
	incq	%r10
	cmpq	%r13, %r10
	je	.LBB0_19
.LBB0_12:                               # %bb7.preheader.i
                                        # =>This Loop Header: Depth=1
                                        #     Child Loop BB0_14 Depth 2
	testq	%rdx, %rdx
	je	.LBB0_18
# %bb.13:                               # %x_l29.i.preheader
                                        #   in Loop: Header=BB0_12 Depth=1
	xorl	%r11d, %r11d
	.p2align	4
.LBB0_14:                               # %x_l29.i
                                        #   Parent Loop BB0_12 Depth=1
                                        # =>  This Inner Loop Header: Depth=2
	cmpq	%r11, %r9
	je	.LBB0_21
# %bb.15:                               # %x_l31.i
                                        #   in Loop: Header=BB0_14 Depth=2
	movq	(%rax,%r11,8), %rsi
	imulq	(%r8,%r11,8), %rsi
	jo	.LBB0_22
# %bb.16:                               # %x_l33.i
                                        #   in Loop: Header=BB0_14 Depth=2
	addq	%rsi, %rcx
	jo	.LBB0_23
# %bb.17:                               # %x_l37.i
                                        #   in Loop: Header=BB0_14 Depth=2
	incq	%r11
	cmpq	%r11, %rdx
	jne	.LBB0_14
	jmp	.LBB0_18
.LBB0_8:
	xorl	%ecx, %ecx
.LBB0_19:                               # %x_fn_main.exit
	callq	x_print_i64
	xorl	%eax, %eax
	.seh_startepilogue
	addq	$184, %rsp
	popq	%rbx
	popq	%rbp
	popq	%rdi
	popq	%rsi
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	.seh_endepilogue
	retq
.LBB0_23:                               # %x_l34.i
	leaq	.L.c2(%rip), %rax
	movq	%rax, 32(%rsp)
	leaq	.L.c0(%rip), %rcx
	leaq	.L.c1(%rip), %rdx
	movl	$26, %r8d
	movl	$21, %r9d
	callq	x_fault
.LBB0_22:                               # %x_l32.i
	leaq	.L.c2(%rip), %rax
	movq	%rax, 32(%rsp)
	leaq	.L.c0(%rip), %rcx
	leaq	.L.c1(%rip), %rdx
	movl	$26, %r8d
	movl	$29, %r9d
	callq	x_fault
.LBB0_21:                               # %x_l30.i
	leaq	.L.c2(%rip), %rax
	movq	%rax, 32(%rsp)
	leaq	.L.c5(%rip), %rcx
	leaq	.L.c6(%rip), %rdx
	movl	$26, %r8d
	movl	$36, %r9d
	callq	x_fault
.LBB0_6:                                # %x_l0.i.i
	movq	%rsi, 32(%rsp)
	leaq	.L.c0(%rip), %rcx
	leaq	.L.c1(%rip), %rdx
	movl	$5, %r8d
	movl	$17, %r9d
	callq	x_fault
.LBB0_20:                               # %x_l2.i.i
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
	.asciz	"benchmarks/perf/dot_i64.x"

.L.c5:                                  # @.c5
	.asciz	"X-INDEX-BOUNDS"

.L.c6:                                  # @.c6
	.asciz	"array index is out of range"

	.addrsig
