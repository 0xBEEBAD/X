	.def	@feat.00;
	.scl	3;
	.type	0;
	.endef
	.globl	@feat.00
@feat.00 = 0
	.file	"dot_i64.ll"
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
	subq	$56, %rsp
	.seh_stackalloc 56
	.seh_endprologue
	leaq	.L.c2(%rip), %r9
	movl	$12, %edx
	movl	$28, %r8d
	xorl	%ecx, %ecx
	callq	x_arg
	movq	%rax, %rcx
	callq	x_fn_parse_5Fi64
	movq	%rax, 48(%rsp)                  # 8-byte Spill
	xorl	%ecx, %ecx
	xorl	%edx, %edx
	callq	x_i64_array_new
	movq	%rax, %rbx
	xorl	%ecx, %ecx
	xorl	%edx, %edx
	callq	x_i64_array_new
	movq	%rax, %r14
	movl	$1024, %ebp                     # imm = 0x400
	movl	$7, %r15d
	movl	$3, %r12d
	movabsq	$-1085102592571150095, %rsi     # imm = 0xF0F0F0F0F0F0F0F1
	movabsq	$-2912643801112034465, %rdi     # imm = 0xD79435E50D79435F
	.p2align	4
.LBB1_1:                                # %x_l16
                                        # =>This Inner Loop Header: Depth=1
	movq	%r15, %rax
	mulq	%rsi
	movq	%rdx, %rax
	andq	$-16, %rax
	shrq	$4, %rdx
	addq	%rax, %rdx
	movq	%r15, %r8
	subq	%rdx, %r8
	movq	%r12, %rax
	mulq	%rdi
	shrq	$4, %rdx
	leaq	(%rdx,%rdx,8), %rax
	leaq	(%rdx,%rax,2), %rax
	movq	%r12, %r13
	subq	%rax, %r13
	movq	%rbx, %rcx
	movq	%r8, %rdx
	callq	x_i64_array_push
	movq	%r14, %rcx
	movq	%r13, %rdx
	callq	x_i64_array_push
	addq	$13, %r15
	addq	$29, %r12
	decq	%rbp
	jne	.LBB1_1
# %bb.2:                                # %bb4.preheader
	movq	48(%rsp), %rdi                  # 8-byte Reload
	testq	%rdi, %rdi
	jle	.LBB1_3
# %bb.4:                                # %bb7.preheader.lr.ph
	movq	16(%rbx), %rax
	xorl	%ecx, %ecx
	xorl	%edx, %edx
	jmp	.LBB1_5
	.p2align	4
.LBB1_16:                               # %x_l39
                                        #   in Loop: Header=BB1_5 Depth=1
	incq	%rdx
	cmpq	%rdi, %rdx
	je	.LBB1_17
.LBB1_5:                                # %bb7.preheader
                                        # =>This Loop Header: Depth=1
                                        #     Child Loop BB1_12 Depth 2
	testq	%rax, %rax
	jle	.LBB1_16
# %bb.6:                                # %x_l29.lr.ph
                                        #   in Loop: Header=BB1_5 Depth=1
	movq	16(%r14), %r8
	testq	%r8, %r8
	jle	.LBB1_18
# %bb.7:                                # %x_l31.peel
                                        #   in Loop: Header=BB1_5 Depth=1
	movq	8(%rbx), %r9
	movq	(%r9), %r11
	movq	8(%r14), %r10
	imulq	(%r10), %r11
	jo	.LBB1_19
# %bb.8:                                # %x_l33.peel
                                        #   in Loop: Header=BB1_5 Depth=1
	addq	%r11, %rcx
	jo	.LBB1_15
# %bb.9:                                # %bb7.peel
                                        #   in Loop: Header=BB1_5 Depth=1
	cmpq	$1, %rax
	je	.LBB1_16
# %bb.10:                               # %x_l29.preheader
                                        #   in Loop: Header=BB1_5 Depth=1
	movl	$1, %r11d
	.p2align	4
.LBB1_12:                               # %x_l29
                                        #   Parent Loop BB1_5 Depth=1
                                        # =>  This Inner Loop Header: Depth=2
	cmpq	%r11, %r8
	je	.LBB1_18
# %bb.13:                               # %x_l31
                                        #   in Loop: Header=BB1_12 Depth=2
	movq	(%r9,%r11,8), %rsi
	imulq	(%r10,%r11,8), %rsi
	jo	.LBB1_19
# %bb.14:                               # %x_l33
                                        #   in Loop: Header=BB1_12 Depth=2
	addq	%rsi, %rcx
	jo	.LBB1_15
# %bb.11:                               # %bb7
                                        #   in Loop: Header=BB1_12 Depth=2
	incq	%r11
	cmpq	%r11, %rax
	jne	.LBB1_12
	jmp	.LBB1_16
.LBB1_3:
	xorl	%ecx, %ecx
.LBB1_17:                               # %bb6
	callq	x_print_i64
	xorl	%eax, %eax
	.seh_startepilogue
	addq	$56, %rsp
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
.LBB1_18:                               # %x_l30
	leaq	.L.c2(%rip), %rax
	movq	%rax, 32(%rsp)
	leaq	.L.c5(%rip), %rcx
	leaq	.L.c6(%rip), %rdx
	movl	$26, %r8d
	movl	$36, %r9d
	callq	x_fault
.LBB1_19:                               # %x_l32
	leaq	.L.c2(%rip), %rax
	movq	%rax, 32(%rsp)
	leaq	.L.c0(%rip), %rcx
	leaq	.L.c1(%rip), %rdx
	movl	$26, %r8d
	movl	$29, %r9d
	callq	x_fault
.LBB1_15:                               # %x_l34
	leaq	.L.c2(%rip), %rax
	movq	%rax, 32(%rsp)
	leaq	.L.c0(%rip), %rcx
	leaq	.L.c1(%rip), %rdx
	movl	$26, %r8d
	movl	$21, %r9d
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
	.asciz	"benchmarks/perf/dot_i64.x"

.L.c5:                                  # @.c5
	.asciz	"X-INDEX-BOUNDS"

.L.c6:                                  # @.c6
	.asciz	"array index is out of range"

	.addrsig
