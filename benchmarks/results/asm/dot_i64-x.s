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
	leaq	.L.c2(%rip), %rsi
	movl	$12, %edx
	movl	$28, %r8d
	xorl	%ecx, %ecx
	movq	%rsi, %r9
	callq	x_arg
	movq	%rax, %rcx
	callq	x_fn_parse_5Fi64
	movq	%rax, 48(%rsp)                  # 8-byte Spill
	xorl	%ecx, %ecx
	xorl	%edx, %edx
	callq	x_array_new
	movq	%rax, %rbx
	xorl	%ecx, %ecx
	xorl	%edx, %edx
	callq	x_array_new
	movq	%rax, %r14
	movl	$1024, %ebp                     # imm = 0x400
	movl	$7, %r15d
	movl	$3, %r12d
	movabsq	$-2912643801112034465, %rdi     # imm = 0xD79435E50D79435F
	.p2align	4
.LBB1_1:                                # %x_l16
                                        # =>This Inner Loop Header: Depth=1
	movq	%r15, %rax
	movabsq	$-1085102592571150095, %rcx     # imm = 0xF0F0F0F0F0F0F0F1
	mulq	%rcx
	movq	%rdx, %rax
	andq	$-16, %rax
	shrq	$4, %rdx
	addq	%rax, %rdx
	movq	%r15, %rcx
	subq	%rdx, %rcx
	movq	%r12, %rax
	mulq	%rdi
	shrq	$4, %rdx
	leaq	(%rdx,%rdx,8), %rax
	leaq	(%rdx,%rax,2), %rax
	movq	%r12, %r13
	subq	%rax, %r13
	callq	x_box_int
	movq	%rbx, %rcx
	movq	%rax, %rdx
	callq	x_array_push
	movq	%r13, %rcx
	callq	x_box_int
	movq	%r14, %rcx
	movq	%rax, %rdx
	callq	x_array_push
	addq	$13, %r15
	addq	$29, %r12
	decq	%rbp
	jne	.LBB1_1
# %bb.2:                                # %bb4.preheader
	movq	48(%rsp), %rdi                  # 8-byte Reload
	xorl	%r15d, %r15d
	testq	%rdi, %rdi
	jle	.LBB1_11
# %bb.3:                                # %bb7.preheader.preheader
	xorl	%ebp, %ebp
	jmp	.LBB1_4
	.p2align	4
.LBB1_10:                               # %x_l35
                                        #   in Loop: Header=BB1_4 Depth=1
	incq	%rbp
	cmpq	%rdi, %rbp
	je	.LBB1_11
.LBB1_4:                                # %bb7.preheader
                                        # =>This Loop Header: Depth=1
                                        #     Child Loop BB1_7 Depth 2
	movq	%rbx, %rcx
	callq	x_array_len
	testq	%rax, %rax
	jle	.LBB1_10
# %bb.5:                                # %bb8.preheader
                                        #   in Loop: Header=BB1_4 Depth=1
	xorl	%r12d, %r12d
	.p2align	4
.LBB1_7:                                # %bb8
                                        #   Parent Loop BB1_4 Depth=1
                                        # =>  This Inner Loop Header: Depth=2
	movq	%rsi, 32(%rsp)
	movl	$26, %r8d
	movl	$29, %r9d
	movq	%rbx, %rcx
	movq	%r12, %rdx
	callq	x_array_index
	movq	%rax, %rcx
	callq	x_unbox_int
	movq	%rax, %r13
	movq	%rsi, 32(%rsp)
	movl	$26, %r8d
	movl	$36, %r9d
	movq	%r14, %rcx
	movq	%r12, %rdx
	callq	x_array_index
	movq	%rax, %rcx
	callq	x_unbox_int
	imulq	%r13, %rax
	jo	.LBB1_12
# %bb.8:                                # %x_l29
                                        #   in Loop: Header=BB1_7 Depth=2
	addq	%rax, %r15
	jo	.LBB1_9
# %bb.6:                                # %bb7
                                        #   in Loop: Header=BB1_7 Depth=2
	incq	%r12
	movq	%rbx, %rcx
	callq	x_array_len
	cmpq	%rax, %r12
	jl	.LBB1_7
	jmp	.LBB1_10
.LBB1_11:                               # %bb6
	movq	%r15, %rcx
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
.LBB1_12:                               # %x_l28
	movq	%rsi, 32(%rsp)
	leaq	.L.c0(%rip), %rcx
	leaq	.L.c1(%rip), %rdx
	movl	$26, %r8d
	movl	$29, %r9d
	callq	x_fault
.LBB1_9:                                # %x_l30
	movq	%rsi, 32(%rsp)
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

	.addrsig
