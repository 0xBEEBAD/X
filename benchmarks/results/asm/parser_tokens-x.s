	.def	@feat.00;
	.scl	3;
	.type	0;
	.endef
	.globl	@feat.00
@feat.00 = 0
	.file	"parser_tokens.ll"
	.def	x_fn_parse_5Fsum;
	.scl	3;
	.type	32;
	.endef
	.text
	.p2align	4                               # -- Begin function x_fn_parse_5Fsum
x_fn_parse_5Fsum:                       # @x_fn_parse_5Fsum
.seh_proc x_fn_parse_5Fsum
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
	cmpq	$0, 16(%rdx)
	je	.LBB0_62
# %bb.1:                                # %x_l9.i6.i122
	movq	%rdx, %rsi
	movq	%rcx, %rdi
	movq	8(%rdx), %rax
	movq	(%rax), %rcx
	cmpq	16(%rdi), %rcx
	jae	.LBB0_63
# %bb.2:                                # %x_l11.i14.i130
	movq	8(%rdi), %rdx
	movq	(%rdx,%rcx,8), %rbx
	incq	%rcx
	movq	%rcx, (%rax)
	cmpq	$103, %rbx
	jne	.LBB0_6
# %bb.3:                                # %x_l13.i23.i215
	movq	%rdi, %rcx
	movq	%rsi, %rdx
	callq	x_fn_parse_5Fsum
	cmpq	$0, 16(%rsi)
	je	.LBB0_64
# %bb.4:                                # %x_l21.i28.i220
	movq	%rax, %rbx
	movq	8(%rsi), %rax
	movq	(%rax), %rcx
	incq	%rcx
	jo	.LBB0_65
# %bb.5:                                # %x_l25.i34.i226
	movq	%rcx, (%rax)
	jmp	.LBB0_6
	.p2align	4
.LBB0_16:                               # %x_fn_parse_5Ffactor.exit.i190
                                        #   in Loop: Header=BB0_6 Depth=1
	imulq	%rax, %rbx
	jo	.LBB0_40
.LBB0_6:                                # %x_fn_parse_5Ffactor.exit38.i138
                                        # =>This Inner Loop Header: Depth=1
	cmpq	$0, 16(%rsi)
	je	.LBB0_17
# %bb.7:                                # %x_l33.i145
                                        #   in Loop: Header=BB0_6 Depth=1
	movq	8(%rsi), %rax
	movq	(%rax), %rcx
	movq	16(%rdi), %rdx
	cmpq	%rdx, %rcx
	jge	.LBB0_19
# %bb.8:                                # %x_l45.i152
                                        #   in Loop: Header=BB0_6 Depth=1
	jae	.LBB0_9
# %bb.18:                               # %x_l47.i155
                                        #   in Loop: Header=BB0_6 Depth=1
	movq	8(%rdi), %r8
	cmpq	$102, (%r8,%rcx,8)
	jne	.LBB0_19
# %bb.10:                               # %x_l41.i170
                                        #   in Loop: Header=BB0_6 Depth=1
	incq	%rcx
	movq	%rcx, (%rax)
	cmpq	$0, 16(%rsi)
	je	.LBB0_62
# %bb.11:                               # %x_l9.i.i174
                                        #   in Loop: Header=BB0_6 Depth=1
	movq	8(%rsi), %rcx
	movq	(%rcx), %rdx
	cmpq	16(%rdi), %rdx
	jae	.LBB0_63
# %bb.12:                               # %x_l11.i.i182
                                        #   in Loop: Header=BB0_6 Depth=1
	movq	8(%rdi), %rax
	movq	(%rax,%rdx,8), %rax
	incq	%rdx
	movq	%rdx, (%rcx)
	cmpq	$103, %rax
	jne	.LBB0_16
# %bb.13:                               # %x_l13.i.i197
                                        #   in Loop: Header=BB0_6 Depth=1
	movq	%rdi, %rcx
	movq	%rsi, %rdx
	callq	x_fn_parse_5Fsum
	cmpq	$0, 16(%rsi)
	je	.LBB0_64
# %bb.14:                               # %x_l21.i.i202
                                        #   in Loop: Header=BB0_6 Depth=1
	movq	8(%rsi), %rcx
	movq	(%rcx), %rdx
	incq	%rdx
	jo	.LBB0_65
# %bb.15:                               # %x_l25.i.i208
                                        #   in Loop: Header=BB0_6 Depth=1
	movq	%rdx, (%rcx)
	jmp	.LBB0_16
	.p2align	4
.LBB0_41:                               # %x_fn_parse_5Fterm.exit118
                                        #   in Loop: Header=BB0_19 Depth=1
	addq	%r14, %rbx
	jo	.LBB0_42
.LBB0_19:                               # %x_l49.preheader
                                        # =>This Loop Header: Depth=1
                                        #     Child Loop BB0_49 Depth 2
                                        #     Child Loop BB0_29 Depth 2
	cmpq	%rdx, %rcx
	jae	.LBB0_22
# %bb.20:                               # %x_l53
                                        #   in Loop: Header=BB0_19 Depth=1
	movq	8(%rdi), %rdx
	movq	(%rdx,%rcx,8), %rdx
	cmpq	$100, %rdx
	je	.LBB0_23
# %bb.21:                               # %x_l53
                                        #   in Loop: Header=BB0_19 Depth=1
	cmpq	$101, %rdx
	jne	.LBB0_22
# %bb.43:                               # %x_l67
                                        #   in Loop: Header=BB0_19 Depth=1
	incq	%rcx
	movq	%rcx, (%rax)
	cmpq	$0, 16(%rsi)
	je	.LBB0_62
# %bb.44:                               # %x_l9.i6.i
                                        #   in Loop: Header=BB0_19 Depth=1
	movq	8(%rsi), %rax
	movq	(%rax), %rcx
	cmpq	16(%rdi), %rcx
	jae	.LBB0_63
# %bb.45:                               # %x_l11.i14.i
                                        #   in Loop: Header=BB0_19 Depth=1
	movq	8(%rdi), %rdx
	movq	(%rdx,%rcx,8), %r14
	incq	%rcx
	movq	%rcx, (%rax)
	cmpq	$103, %r14
	jne	.LBB0_49
# %bb.46:                               # %x_l13.i23.i
                                        #   in Loop: Header=BB0_19 Depth=1
	movq	%rdi, %rcx
	movq	%rsi, %rdx
	callq	x_fn_parse_5Fsum
	cmpq	$0, 16(%rsi)
	je	.LBB0_64
# %bb.47:                               # %x_l21.i28.i
                                        #   in Loop: Header=BB0_19 Depth=1
	movq	%rax, %r14
	movq	8(%rsi), %rax
	movq	(%rax), %rcx
	incq	%rcx
	jo	.LBB0_65
# %bb.48:                               # %x_l25.i34.i
                                        #   in Loop: Header=BB0_19 Depth=1
	movq	%rcx, (%rax)
	jmp	.LBB0_49
	.p2align	4
.LBB0_59:                               # %x_fn_parse_5Ffactor.exit.i
                                        #   in Loop: Header=BB0_49 Depth=2
	imulq	%rax, %r14
	jo	.LBB0_40
.LBB0_49:                               # %x_fn_parse_5Ffactor.exit38.i
                                        #   Parent Loop BB0_19 Depth=1
                                        # =>  This Inner Loop Header: Depth=2
	cmpq	$0, 16(%rsi)
	je	.LBB0_17
# %bb.50:                               # %x_l33.i
                                        #   in Loop: Header=BB0_49 Depth=2
	movq	8(%rsi), %rax
	movq	(%rax), %rcx
	movq	16(%rdi), %rdx
	cmpq	%rdx, %rcx
	jge	.LBB0_60
# %bb.51:                               # %x_l45.i
                                        #   in Loop: Header=BB0_49 Depth=2
	jae	.LBB0_9
# %bb.52:                               # %x_l47.i
                                        #   in Loop: Header=BB0_49 Depth=2
	movq	8(%rdi), %r8
	cmpq	$102, (%r8,%rcx,8)
	jne	.LBB0_60
# %bb.53:                               # %x_l41.i
                                        #   in Loop: Header=BB0_49 Depth=2
	incq	%rcx
	movq	%rcx, (%rax)
	cmpq	$0, 16(%rsi)
	je	.LBB0_62
# %bb.54:                               # %x_l9.i.i
                                        #   in Loop: Header=BB0_49 Depth=2
	movq	8(%rsi), %rcx
	movq	(%rcx), %rdx
	cmpq	16(%rdi), %rdx
	jae	.LBB0_63
# %bb.55:                               # %x_l11.i.i
                                        #   in Loop: Header=BB0_49 Depth=2
	movq	8(%rdi), %rax
	movq	(%rax,%rdx,8), %rax
	incq	%rdx
	movq	%rdx, (%rcx)
	cmpq	$103, %rax
	jne	.LBB0_59
# %bb.56:                               # %x_l13.i.i
                                        #   in Loop: Header=BB0_49 Depth=2
	movq	%rdi, %rcx
	movq	%rsi, %rdx
	callq	x_fn_parse_5Fsum
	cmpq	$0, 16(%rsi)
	je	.LBB0_64
# %bb.57:                               # %x_l21.i.i
                                        #   in Loop: Header=BB0_49 Depth=2
	movq	8(%rsi), %rcx
	movq	(%rcx), %rdx
	incq	%rdx
	jo	.LBB0_65
# %bb.58:                               # %x_l25.i.i
                                        #   in Loop: Header=BB0_49 Depth=2
	movq	%rdx, (%rcx)
	jmp	.LBB0_59
	.p2align	4
.LBB0_23:                               # %x_l57
                                        #   in Loop: Header=BB0_19 Depth=1
	incq	%rcx
	movq	%rcx, (%rax)
	cmpq	$0, 16(%rsi)
	je	.LBB0_62
# %bb.24:                               # %x_l9.i6.i10
                                        #   in Loop: Header=BB0_19 Depth=1
	movq	8(%rsi), %rax
	movq	(%rax), %rcx
	cmpq	16(%rdi), %rcx
	jae	.LBB0_63
# %bb.25:                               # %x_l11.i14.i18
                                        #   in Loop: Header=BB0_19 Depth=1
	movq	8(%rdi), %rdx
	movq	(%rdx,%rcx,8), %r14
	incq	%rcx
	movq	%rcx, (%rax)
	cmpq	$103, %r14
	jne	.LBB0_29
# %bb.26:                               # %x_l13.i23.i103
                                        #   in Loop: Header=BB0_19 Depth=1
	movq	%rdi, %rcx
	movq	%rsi, %rdx
	callq	x_fn_parse_5Fsum
	cmpq	$0, 16(%rsi)
	je	.LBB0_64
# %bb.27:                               # %x_l21.i28.i108
                                        #   in Loop: Header=BB0_19 Depth=1
	movq	%rax, %r14
	movq	8(%rsi), %rax
	movq	(%rax), %rcx
	incq	%rcx
	jo	.LBB0_65
# %bb.28:                               # %x_l25.i34.i114
                                        #   in Loop: Header=BB0_19 Depth=1
	movq	%rcx, (%rax)
	jmp	.LBB0_29
	.p2align	4
.LBB0_39:                               # %x_fn_parse_5Ffactor.exit.i78
                                        #   in Loop: Header=BB0_29 Depth=2
	imulq	%rax, %r14
	jo	.LBB0_40
.LBB0_29:                               # %x_fn_parse_5Ffactor.exit38.i26
                                        #   Parent Loop BB0_19 Depth=1
                                        # =>  This Inner Loop Header: Depth=2
	cmpq	$0, 16(%rsi)
	je	.LBB0_17
# %bb.30:                               # %x_l33.i33
                                        #   in Loop: Header=BB0_29 Depth=2
	movq	8(%rsi), %rax
	movq	(%rax), %rcx
	movq	16(%rdi), %rdx
	cmpq	%rdx, %rcx
	jge	.LBB0_41
# %bb.31:                               # %x_l45.i40
                                        #   in Loop: Header=BB0_29 Depth=2
	jae	.LBB0_9
# %bb.32:                               # %x_l47.i43
                                        #   in Loop: Header=BB0_29 Depth=2
	movq	8(%rdi), %r8
	cmpq	$102, (%r8,%rcx,8)
	jne	.LBB0_41
# %bb.33:                               # %x_l41.i58
                                        #   in Loop: Header=BB0_29 Depth=2
	incq	%rcx
	movq	%rcx, (%rax)
	cmpq	$0, 16(%rsi)
	je	.LBB0_62
# %bb.34:                               # %x_l9.i.i62
                                        #   in Loop: Header=BB0_29 Depth=2
	movq	8(%rsi), %rcx
	movq	(%rcx), %rdx
	cmpq	16(%rdi), %rdx
	jae	.LBB0_63
# %bb.35:                               # %x_l11.i.i70
                                        #   in Loop: Header=BB0_29 Depth=2
	movq	8(%rdi), %rax
	movq	(%rax,%rdx,8), %rax
	incq	%rdx
	movq	%rdx, (%rcx)
	cmpq	$103, %rax
	jne	.LBB0_39
# %bb.36:                               # %x_l13.i.i85
                                        #   in Loop: Header=BB0_29 Depth=2
	movq	%rdi, %rcx
	movq	%rsi, %rdx
	callq	x_fn_parse_5Fsum
	cmpq	$0, 16(%rsi)
	je	.LBB0_64
# %bb.37:                               # %x_l21.i.i90
                                        #   in Loop: Header=BB0_29 Depth=2
	movq	8(%rsi), %rcx
	movq	(%rcx), %rdx
	incq	%rdx
	jo	.LBB0_65
# %bb.38:                               # %x_l25.i.i96
                                        #   in Loop: Header=BB0_29 Depth=2
	movq	%rdx, (%rcx)
	jmp	.LBB0_39
	.p2align	4
.LBB0_60:                               # %x_fn_parse_5Fterm.exit
                                        #   in Loop: Header=BB0_19 Depth=1
	subq	%r14, %rbx
	jno	.LBB0_19
# %bb.61:                               # %x_l72
	leaq	.L.c2(%rip), %rax
	movq	%rax, 32(%rsp)
	leaq	.L.c0(%rip), %rcx
	leaq	.L.c1(%rip), %rdx
	movl	$45, %r8d
	movl	$21, %r9d
	callq	x_fault
.LBB0_22:                               # %common.ret
	movq	%rbx, %rax
	.seh_startepilogue
	addq	$40, %rsp
	popq	%rbx
	popq	%rdi
	popq	%rsi
	popq	%r14
	.seh_endepilogue
	retq
.LBB0_17:                               # %x_l32.i214
	leaq	.L.c2(%rip), %rax
	movq	%rax, 32(%rsp)
	leaq	.L.c3(%rip), %rcx
	leaq	.L.c4(%rip), %rdx
	movl	$26, %r8d
	movl	$11, %r9d
	callq	x_fault
.LBB0_62:                               # %x_l8.i37.i229
	leaq	.L.c2(%rip), %rax
	movq	%rax, 32(%rsp)
	leaq	.L.c3(%rip), %rcx
	leaq	.L.c4(%rip), %rdx
	movl	$12, %r8d
	movl	$17, %r9d
	callq	x_fault
.LBB0_63:                               # %x_l10.i13.i129
	leaq	.L.c2(%rip), %rax
	movq	%rax, 32(%rsp)
	leaq	.L.c3(%rip), %rcx
	leaq	.L.c4(%rip), %rdx
	movl	$13, %r8d
	movl	$17, %r9d
	callq	x_fault
.LBB0_40:                               # %x_l42.i196
	leaq	.L.c2(%rip), %rax
	movq	%rax, 32(%rsp)
	leaq	.L.c0(%rip), %rcx
	leaq	.L.c1(%rip), %rdx
	movl	$29, %r8d
	movl	$17, %r9d
	callq	x_fault
.LBB0_9:                                # %x_l46.i154
	leaq	.L.c2(%rip), %rax
	movq	%rax, 32(%rsp)
	leaq	.L.c3(%rip), %rcx
	leaq	.L.c4(%rip), %rdx
	movl	$26, %r8d
	movl	$36, %r9d
	callq	x_fault
.LBB0_64:                               # %x_l18.i36.i228
	leaq	.L.c2(%rip), %rax
	movq	%rax, 32(%rsp)
	leaq	.L.c3(%rip), %rcx
	leaq	.L.c4(%rip), %rdx
	movl	$17, %r8d
	movl	$9, %r9d
	callq	x_fault
.LBB0_65:                               # %x_l22.i35.i227
	leaq	.L.c2(%rip), %rax
	movq	%rax, 32(%rsp)
	leaq	.L.c0(%rip), %rcx
	leaq	.L.c1(%rip), %rdx
	movl	$17, %r8d
	movl	$18, %r9d
	callq	x_fault
.LBB0_42:                               # %x_l62
	leaq	.L.c2(%rip), %rax
	movq	%rax, 32(%rsp)
	leaq	.L.c0(%rip), %rcx
	leaq	.L.c1(%rip), %rdx
	movl	$41, %r8d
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
	pushq	%rbx
	.seh_pushreg %rbx
	subq	$336, %rsp                      # imm = 0x150
	.seh_stackalloc 336
	.seh_endprologue
	callq	x_set_args
	leaq	.L.c2(%rip), %rsi
	xorl	%r15d, %r15d
	movl	$54, %edx
	movl	$28, %r8d
	xorl	%ecx, %ecx
	movq	%rsi, %r9
	callq	x_arg
	movq	%rax, %rdi
	movq	%rax, %rcx
	callq	x_str_len_cp
	testq	%rax, %rax
	jle	.LBB1_7
# %bb.1:                                # %bb2.i.i.preheader
	xorl	%r15d, %r15d
	xorl	%ebx, %ebx
	.p2align	4
.LBB1_3:                                # %bb2.i.i
                                        # =>This Inner Loop Header: Depth=1
	imulq	$10, %r15, %r15
	jo	.LBB1_6
# %bb.4:                                # %x_l1.i.i
                                        #   in Loop: Header=BB1_3 Depth=1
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
	jo	.LBB1_16
# %bb.5:                                # %x_l3.i.i
                                        #   in Loop: Header=BB1_3 Depth=1
	addq	%rax, %r15
	jo	.LBB1_6
# %bb.2:                                # %bb1.i.i
                                        #   in Loop: Header=BB1_3 Depth=1
	incq	%rbx
	movq	%rdi, %rcx
	callq	x_str_len_cp
	cmpq	%rax, %rbx
	jl	.LBB1_3
.LBB1_7:                                # %x_fn_parse_5Fi64.exit.i
	leaq	80(%rsp), %rax
	movl	$6, 40(%rsp)
	movq	%rax, 48(%rsp)
	movq	$23, 56(%rsp)
	movq	$23, 64(%rsp)
	movq	$103, 80(%rsp)
	movq	$103, 88(%rsp)
	movq	$1, 96(%rsp)
	movq	$100, 104(%rsp)
	movq	$2, 112(%rsp)
	movq	$104, 120(%rsp)
	movq	$102, 128(%rsp)
	movq	$4, 136(%rsp)
	movq	$101, 144(%rsp)
	movq	$103, 152(%rsp)
	movq	$5, 160(%rsp)
	movq	$100, 168(%rsp)
	movq	$6, 176(%rsp)
	movq	$104, 184(%rsp)
	movq	$104, 192(%rsp)
	movq	$102, 200(%rsp)
	movq	$103, 208(%rsp)
	movq	$7, 216(%rsp)
	movq	$100, 224(%rsp)
	movq	$8, 232(%rsp)
	movq	$102, 240(%rsp)
	movq	$9, 248(%rsp)
	movq	$104, 256(%rsp)
	testq	%r15, %r15
	jle	.LBB1_8
# %bb.10:                               # %bb2.lr.ph.i
	leaq	304(%rsp), %r12
	xorl	%edi, %edi
	movabsq	$2049638230412172402, %r13      # imm = 0x1C71C71C71C71C72
	leaq	40(%rsp), %rbx
	leaq	264(%rsp), %r14
	.p2align	4
.LBB1_12:                               # %bb2.i
                                        # =>This Inner Loop Header: Depth=1
	cmpq	$2, 56(%rsp)
	jbe	.LBB1_17
# %bb.13:                               # %x_l86.i
                                        #   in Loop: Header=BB1_12 Depth=1
	movq	48(%rsp), %r8
	movq	16(%r8), %rcx
	movq	%rcx, %rax
	imulq	%r13
	movq	%rdx, %rax
	shrq	$63, %rax
	addq	%rdx, %rax
	leaq	(%rax,%rax,8), %rax
	negq	%rax
	addq	%rcx, %rax
	incq	%rax
	movq	%rax, 16(%r8)
	cmpq	$17, 56(%rsp)
	jbe	.LBB1_18
# %bb.14:                               # %x_l99.i
                                        #   in Loop: Header=BB1_12 Depth=1
	movq	48(%rsp), %r8
	movq	136(%r8), %rcx
	movq	%rcx, %rax
	imulq	%r13
	movq	%rdx, %rax
	shrq	$63, %rax
	addq	%rdx, %rax
	leaq	(%rax,%rax,8), %rax
	negq	%rax
	addq	%rcx, %rax
	incq	%rax
	movq	%rax, 136(%r8)
	movl	$6, 264(%rsp)
	movq	%r12, 272(%rsp)
	movq	$1, 280(%rsp)
	movq	$4, 288(%rsp)
	movq	$0, 304(%rsp)
	movq	%rbx, %rcx
	movq	%r14, %rdx
	callq	x_fn_parse_5Fsum
	addq	%rax, %rdi
	jo	.LBB1_15
# %bb.11:                               # %bb1.i
                                        #   in Loop: Header=BB1_12 Depth=1
	decq	%r15
	jne	.LBB1_12
	jmp	.LBB1_9
.LBB1_8:
	xorl	%edi, %edi
.LBB1_9:                                # %x_fn_main.exit
	movq	%rdi, %rcx
	callq	x_print_i64
	xorl	%eax, %eax
	.seh_startepilogue
	addq	$336, %rsp                      # imm = 0x150
	popq	%rbx
	popq	%rdi
	popq	%rsi
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	.seh_endepilogue
	retq
.LBB1_6:                                # %x_l0.i.i
	movq	%rsi, 32(%rsp)
	leaq	.L.c0(%rip), %rcx
	leaq	.L.c1(%rip), %rdx
	movl	$5, %r8d
	movl	$17, %r9d
	callq	x_fault
.LBB1_16:                               # %x_l2.i.i
	movq	%rsi, 32(%rsp)
	leaq	.L.c0(%rip), %rcx
	leaq	.L.c1(%rip), %rdx
	movl	$5, %r8d
	movl	$31, %r9d
	callq	x_fault
.LBB1_17:                               # %x_l74.i
	movq	%rsi, 32(%rsp)
	leaq	.L.c3(%rip), %rcx
	leaq	.L.c4(%rip), %rdx
	movl	$59, %r8d
	movl	$9, %r9d
	callq	x_fault
.LBB1_18:                               # %x_l87.i
	movq	%rsi, 32(%rsp)
	leaq	.L.c3(%rip), %rcx
	leaq	.L.c4(%rip), %rdx
	movl	$60, %r8d
	movl	$9, %r9d
	callq	x_fault
.LBB1_15:                               # %x_l100.i
	movq	%rsi, 32(%rsp)
	leaq	.L.c0(%rip), %rcx
	leaq	.L.c1(%rip), %rdx
	movl	$63, %r8d
	movl	$17, %r9d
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
	.asciz	"benchmarks/perf/parser_tokens.x"

.L.c3:                                  # @.c3
	.asciz	"X-INDEX-BOUNDS"

.L.c4:                                  # @.c4
	.asciz	"array index is out of range"

	.addrsig
