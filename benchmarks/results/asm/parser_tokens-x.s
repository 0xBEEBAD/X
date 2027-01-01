	.def	@feat.00;
	.scl	3;
	.type	0;
	.endef
	.globl	@feat.00
@feat.00 = 0
	.file	"parser_tokens.ll"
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
	.def	x_fn_parse_5Ffactor;
	.scl	2;
	.type	32;
	.endef
	.globl	x_fn_parse_5Ffactor             # -- Begin function x_fn_parse_5Ffactor
	.p2align	4
x_fn_parse_5Ffactor:                    # @x_fn_parse_5Ffactor
.seh_proc x_fn_parse_5Ffactor
# %bb.0:                                # %entry
	pushq	%r15
	.seh_pushreg %r15
	pushq	%r14
	.seh_pushreg %r14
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
	movq	%rdx, %rsi
	movq	%rcx, %r14
	leaq	.L.c2(%rip), %r15
	movq	%r15, 32(%rsp)
	movl	$12, %r8d
	movl	$17, %r9d
	movq	%rdx, %rcx
	xorl	%edx, %edx
	callq	x_i64_array_index
	movq	%rax, %rbx
	movq	%r15, 32(%rsp)
	movl	$13, %r8d
	movl	$17, %r9d
	movq	%r14, %rcx
	movq	%rax, %rdx
	callq	x_i64_array_index
	incq	%rbx
	seto	%bpl
	cmpq	$103, %rax
	jne	.LBB1_4
# %bb.1:                                # %bb1
	movq	%r15, 32(%rsp)
	movl	$15, %r8d
	movl	$9, %r9d
	movq	%rsi, %rcx
	xorl	%edx, %edx
	callq	x_check_index
	testb	%bpl, %bpl
	jne	.LBB1_7
# %bb.2:                                # %x_l9
	movq	%r15, 40(%rsp)
	movq	$9, 32(%rsp)
	movl	$15, %r9d
	movq	%rsi, %rcx
	xorl	%edx, %edx
	movq	%rbx, %r8
	callq	x_i64_array_set
	movq	%r14, %rcx
	movq	%rsi, %rdx
	callq	x_fn_parse_5Fsum
	movq	%rax, %rdi
	movq	%r15, 32(%rsp)
	movl	$17, %r8d
	movl	$9, %r9d
	movq	%rsi, %rcx
	xorl	%edx, %edx
	callq	x_check_index
	movq	%r15, 32(%rsp)
	movl	$17, %r8d
	movl	$18, %r9d
	movq	%rsi, %rcx
	xorl	%edx, %edx
	callq	x_i64_array_index
	incq	%rax
	jo	.LBB1_9
# %bb.3:                                # %x_l11
	movq	%r15, 40(%rsp)
	movq	$9, 32(%rsp)
	movl	$17, %r9d
	movq	%rsi, %rcx
	xorl	%edx, %edx
	movq	%rax, %r8
	jmp	.LBB1_6
.LBB1_4:                                # %bb3
	movq	%rax, %rdi
	movq	%r15, 32(%rsp)
	movl	$20, %r8d
	movl	$5, %r9d
	movq	%rsi, %rcx
	xorl	%edx, %edx
	callq	x_check_index
	testb	%bpl, %bpl
	jne	.LBB1_8
# %bb.5:                                # %x_l13
	movq	%r15, 40(%rsp)
	movq	$5, 32(%rsp)
	movl	$20, %r9d
	movq	%rsi, %rcx
	xorl	%edx, %edx
	movq	%rbx, %r8
.LBB1_6:                                # %common.ret
	callq	x_i64_array_set
	movq	%rdi, %rax
	.seh_startepilogue
	addq	$56, %rsp
	popq	%rbx
	popq	%rbp
	popq	%rdi
	popq	%rsi
	popq	%r14
	popq	%r15
	.seh_endepilogue
	retq
.LBB1_7:                                # %x_l8
	movq	%r15, 32(%rsp)
	leaq	.L.c0(%rip), %rcx
	leaq	.L.c1(%rip), %rdx
	movl	$15, %r8d
	movl	$18, %r9d
	callq	x_fault
.LBB1_8:                                # %x_l12
	movq	%r15, 32(%rsp)
	leaq	.L.c0(%rip), %rcx
	leaq	.L.c1(%rip), %rdx
	movl	$20, %r8d
	movl	$14, %r9d
	callq	x_fault
.LBB1_9:                                # %x_l10
	movq	%r15, 32(%rsp)
	leaq	.L.c0(%rip), %rcx
	leaq	.L.c1(%rip), %rdx
	movl	$17, %r8d
	movl	$18, %r9d
	callq	x_fault
	int3
	.seh_endproc
                                        # -- End function
	.def	x_fn_parse_5Fterm;
	.scl	2;
	.type	32;
	.endef
	.globl	x_fn_parse_5Fterm               # -- Begin function x_fn_parse_5Fterm
	.p2align	4
x_fn_parse_5Fterm:                      # @x_fn_parse_5Fterm
.seh_proc x_fn_parse_5Fterm
# %bb.0:                                # %entry
	pushq	%r15
	.seh_pushreg %r15
	pushq	%r14
	.seh_pushreg %r14
	pushq	%rsi
	.seh_pushreg %rsi
	pushq	%rdi
	.seh_pushreg %rdi
	pushq	%rbx
	.seh_pushreg %rbx
	subq	$48, %rsp
	.seh_stackalloc 48
	.seh_endprologue
	movq	%rdx, %rdi
	movq	%rcx, %rbx
	callq	x_fn_parse_5Ffactor
	movq	%rax, %rsi
	leaq	.L.c2(%rip), %r15
	.p2align	4
.LBB2_1:                                # %entry
                                        # =>This Inner Loop Header: Depth=1
	movq	%r15, 32(%rsp)
	movl	$26, %r8d
	movl	$11, %r9d
	movq	%rdi, %rcx
	xorl	%edx, %edx
	callq	x_i64_array_index
	movq	%rax, %r14
	movq	%rbx, %rcx
	callq	x_array_len
	cmpq	%rax, %r14
	jge	.LBB2_7
# %bb.2:                                # %bb4
                                        #   in Loop: Header=BB2_1 Depth=1
	movq	%r15, 32(%rsp)
	movl	$26, %r8d
	movl	$43, %r9d
	movq	%rdi, %rcx
	xorl	%edx, %edx
	callq	x_i64_array_index
	movq	%r15, 32(%rsp)
	movl	$26, %r8d
	movl	$36, %r9d
	movq	%rbx, %rcx
	movq	%rax, %rdx
	callq	x_i64_array_index
	cmpq	$102, %rax
	jne	.LBB2_7
# %bb.3:                                # %bb2
                                        #   in Loop: Header=BB2_1 Depth=1
	movq	%r15, 32(%rsp)
	movl	$27, %r8d
	movl	$9, %r9d
	movq	%rdi, %rcx
	xorl	%edx, %edx
	callq	x_check_index
	movq	%r15, 32(%rsp)
	movl	$27, %r8d
	movl	$18, %r9d
	movq	%rdi, %rcx
	xorl	%edx, %edx
	callq	x_i64_array_index
	incq	%rax
	jo	.LBB2_6
# %bb.4:                                # %x_l15
                                        #   in Loop: Header=BB2_1 Depth=1
	movq	%r15, 40(%rsp)
	movq	$9, 32(%rsp)
	movl	$27, %r9d
	movq	%rdi, %rcx
	xorl	%edx, %edx
	movq	%rax, %r8
	callq	x_i64_array_set
	movq	%rbx, %rcx
	movq	%rdi, %rdx
	callq	x_fn_parse_5Ffactor
	imulq	%rax, %rsi
	jno	.LBB2_1
# %bb.5:                                # %x_l16
	movq	%r15, 32(%rsp)
	leaq	.L.c0(%rip), %rcx
	leaq	.L.c1(%rip), %rdx
	movl	$29, %r8d
	movl	$17, %r9d
	callq	x_fault
.LBB2_7:                                # %bb3
	movq	%rsi, %rax
	.seh_startepilogue
	addq	$48, %rsp
	popq	%rbx
	popq	%rdi
	popq	%rsi
	popq	%r14
	popq	%r15
	.seh_endepilogue
	retq
.LBB2_6:                                # %x_l14
	movq	%r15, 32(%rsp)
	leaq	.L.c0(%rip), %rcx
	leaq	.L.c1(%rip), %rdx
	movl	$27, %r8d
	movl	$18, %r9d
	callq	x_fault
	int3
	.seh_endproc
                                        # -- End function
	.def	x_fn_parse_5Fsum;
	.scl	2;
	.type	32;
	.endef
	.globl	x_fn_parse_5Fsum                # -- Begin function x_fn_parse_5Fsum
	.p2align	4
x_fn_parse_5Fsum:                       # @x_fn_parse_5Fsum
.seh_proc x_fn_parse_5Fsum
# %bb.0:                                # %entry
	pushq	%r15
	.seh_pushreg %r15
	pushq	%r14
	.seh_pushreg %r14
	pushq	%rsi
	.seh_pushreg %rsi
	pushq	%rdi
	.seh_pushreg %rdi
	pushq	%rbx
	.seh_pushreg %rbx
	subq	$48, %rsp
	.seh_stackalloc 48
	.seh_endprologue
	movq	%rdx, %rdi
	movq	%rcx, %rbx
	callq	x_fn_parse_5Fterm
	movq	%rax, %rsi
	leaq	.L.c2(%rip), %r15
	.p2align	4
.LBB3_1:                                # %entry
                                        # =>This Inner Loop Header: Depth=1
	movq	%r15, 32(%rsp)
	movl	$36, %r8d
	movl	$11, %r9d
	movq	%rdi, %rcx
	xorl	%edx, %edx
	callq	x_i64_array_index
	movq	%rax, %r14
	movq	%rbx, %rcx
	callq	x_array_len
	cmpq	%rax, %r14
	jge	.LBB3_4
# %bb.2:                                # %bb2
                                        #   in Loop: Header=BB3_1 Depth=1
	movq	%r15, 32(%rsp)
	movl	$37, %r8d
	movl	$28, %r9d
	movq	%rdi, %rcx
	xorl	%edx, %edx
	callq	x_i64_array_index
	movq	%r15, 32(%rsp)
	movl	$37, %r8d
	movl	$21, %r9d
	movq	%rbx, %rcx
	movq	%rax, %rdx
	callq	x_i64_array_index
	cmpq	$100, %rax
	je	.LBB3_5
# %bb.3:                                # %bb2
                                        #   in Loop: Header=BB3_1 Depth=1
	cmpq	$101, %rax
	jne	.LBB3_4
# %bb.8:                                # %bb7
                                        #   in Loop: Header=BB3_1 Depth=1
	movq	%r15, 32(%rsp)
	movl	$43, %r8d
	movl	$13, %r9d
	movq	%rdi, %rcx
	xorl	%edx, %edx
	callq	x_check_index
	movq	%r15, 32(%rsp)
	movl	$43, %r8d
	movl	$22, %r9d
	movq	%rdi, %rcx
	xorl	%edx, %edx
	callq	x_i64_array_index
	incq	%rax
	jo	.LBB3_12
# %bb.9:                                # %x_l23
                                        #   in Loop: Header=BB3_1 Depth=1
	movq	%r15, 40(%rsp)
	movq	$13, 32(%rsp)
	movl	$43, %r9d
	movq	%rdi, %rcx
	xorl	%edx, %edx
	movq	%rax, %r8
	callq	x_i64_array_set
	movq	%rbx, %rcx
	movq	%rdi, %rdx
	callq	x_fn_parse_5Fterm
	subq	%rax, %rsi
	jno	.LBB3_1
	jmp	.LBB3_10
	.p2align	4
.LBB3_5:                                # %bb4
                                        #   in Loop: Header=BB3_1 Depth=1
	movq	%r15, 32(%rsp)
	movl	$39, %r8d
	movl	$13, %r9d
	movq	%rdi, %rcx
	xorl	%edx, %edx
	callq	x_check_index
	movq	%r15, 32(%rsp)
	movl	$39, %r8d
	movl	$22, %r9d
	movq	%rdi, %rcx
	xorl	%edx, %edx
	callq	x_i64_array_index
	incq	%rax
	jo	.LBB3_11
# %bb.6:                                # %x_l19
                                        #   in Loop: Header=BB3_1 Depth=1
	movq	%r15, 40(%rsp)
	movq	$13, 32(%rsp)
	movl	$39, %r9d
	movq	%rdi, %rcx
	xorl	%edx, %edx
	movq	%rax, %r8
	callq	x_i64_array_set
	movq	%rbx, %rcx
	movq	%rdi, %rdx
	callq	x_fn_parse_5Fterm
	addq	%rax, %rsi
	jno	.LBB3_1
# %bb.7:                                # %x_l20
	movq	%r15, 32(%rsp)
	leaq	.L.c0(%rip), %rcx
	leaq	.L.c1(%rip), %rdx
	movl	$41, %r8d
	movl	$21, %r9d
	callq	x_fault
.LBB3_4:                                # %common.ret
	movq	%rsi, %rax
	.seh_startepilogue
	addq	$48, %rsp
	popq	%rbx
	popq	%rdi
	popq	%rsi
	popq	%r14
	popq	%r15
	.seh_endepilogue
	retq
.LBB3_12:                               # %x_l22
	movq	%r15, 32(%rsp)
	leaq	.L.c0(%rip), %rcx
	leaq	.L.c1(%rip), %rdx
	movl	$43, %r8d
	movl	$22, %r9d
	callq	x_fault
.LBB3_10:                               # %x_l24
	movq	%r15, 32(%rsp)
	leaq	.L.c0(%rip), %rcx
	leaq	.L.c1(%rip), %rdx
	movl	$45, %r8d
	movl	$21, %r9d
	callq	x_fault
.LBB3_11:                               # %x_l18
	movq	%r15, 32(%rsp)
	leaq	.L.c0(%rip), %rcx
	leaq	.L.c1(%rip), %rdx
	movl	$39, %r8d
	movl	$22, %r9d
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
	pushq	%r12
	.seh_pushreg %r12
	pushq	%rsi
	.seh_pushreg %rsi
	pushq	%rdi
	.seh_pushreg %rdi
	pushq	%rbx
	.seh_pushreg %rbx
	subq	$248, %rsp
	.seh_stackalloc 248
	.seh_endprologue
	leaq	.L.c2(%rip), %rsi
	movl	$54, %edx
	movl	$28, %r8d
	xorl	%ecx, %ecx
	movq	%rsi, %r9
	callq	x_arg
	movq	%rax, %rcx
	callq	x_fn_parse_5Fi64
	movq	%rax, %rdi
	movq	$103, 64(%rsp)
	movq	$103, 72(%rsp)
	movq	$1, 80(%rsp)
	movq	$100, 88(%rsp)
	movq	$2, 96(%rsp)
	movq	$104, 104(%rsp)
	movq	$102, 112(%rsp)
	movq	$4, 120(%rsp)
	movq	$101, 128(%rsp)
	movq	$103, 136(%rsp)
	movq	$5, 144(%rsp)
	movq	$100, 152(%rsp)
	movq	$6, 160(%rsp)
	movq	$104, 168(%rsp)
	movq	$104, 176(%rsp)
	movq	$102, 184(%rsp)
	movq	$103, 192(%rsp)
	movq	$7, 200(%rsp)
	movq	$100, 208(%rsp)
	movq	$8, 216(%rsp)
	movq	$102, 224(%rsp)
	movq	$9, 232(%rsp)
	movq	$104, 240(%rsp)
	leaq	64(%rsp), %rdx
	movl	$23, %ecx
	callq	x_i64_array_new
	movq	%rax, %rbx
	xorl	%eax, %eax
	testq	%rdi, %rdi
	jle	.LBB4_5
# %bb.1:                                # %bb2.preheader
	xorl	%eax, %eax
	movabsq	$2049638230412172402, %r15      # imm = 0x1C71C71C71C71C72
	leaq	56(%rsp), %r14
	.p2align	4
.LBB4_3:                                # %bb2
                                        # =>This Inner Loop Header: Depth=1
	movq	%rax, %r12
	movq	%rsi, 32(%rsp)
	movl	$2, %edx
	movl	$59, %r8d
	movl	$9, %r9d
	movq	%rbx, %rcx
	callq	x_check_index
	movq	%rsi, 32(%rsp)
	movl	$2, %edx
	movl	$59, %r8d
	movl	$22, %r9d
	movq	%rbx, %rcx
	callq	x_i64_array_index
	movq	%rax, %rcx
	imulq	%r15
	movq	%rdx, %rax
	shrq	$63, %rax
	addq	%rdx, %rax
	leaq	(%rax,%rax,8), %rax
	negq	%rax
	leaq	(%rcx,%rax), %r8
	incq	%r8
	movq	%rsi, 40(%rsp)
	movq	$9, 32(%rsp)
	movl	$2, %edx
	movl	$59, %r9d
	movq	%rbx, %rcx
	callq	x_i64_array_set
	movq	%rsi, 32(%rsp)
	movl	$17, %edx
	movl	$60, %r8d
	movl	$9, %r9d
	movq	%rbx, %rcx
	callq	x_check_index
	movq	%rsi, 32(%rsp)
	movl	$17, %edx
	movl	$60, %r8d
	movl	$23, %r9d
	movq	%rbx, %rcx
	callq	x_i64_array_index
	movq	%rax, %rcx
	imulq	%r15
	movq	%rdx, %rax
	shrq	$63, %rax
	addq	%rdx, %rax
	leaq	(%rax,%rax,8), %rax
	negq	%rax
	leaq	(%rcx,%rax), %r8
	incq	%r8
	movq	%rsi, 40(%rsp)
	movq	$9, 32(%rsp)
	movl	$17, %edx
	movl	$60, %r9d
	movq	%rbx, %rcx
	callq	x_i64_array_set
	movq	$0, 56(%rsp)
	movl	$1, %ecx
	movq	%r14, %rdx
	callq	x_i64_array_new
	movq	%rbx, %rcx
	movq	%rax, %rdx
	callq	x_fn_parse_5Fsum
	addq	%r12, %rax
	jo	.LBB4_4
# %bb.2:                                # %bb1
                                        #   in Loop: Header=BB4_3 Depth=1
	decq	%rdi
	jne	.LBB4_3
.LBB4_5:                                # %bb3
	movq	%rax, %rcx
	callq	x_print_i64
	xorl	%eax, %eax
	.seh_startepilogue
	addq	$248, %rsp
	popq	%rbx
	popq	%rdi
	popq	%rsi
	popq	%r12
	popq	%r14
	popq	%r15
	.seh_endepilogue
	retq
.LBB4_4:                                # %x_l40
	movq	%rsi, 32(%rsp)
	leaq	.L.c0(%rip), %rcx
	leaq	.L.c1(%rip), %rdx
	movl	$63, %r8d
	movl	$17, %r9d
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
	.asciz	"benchmarks/perf/parser_tokens.x"

	.addrsig
