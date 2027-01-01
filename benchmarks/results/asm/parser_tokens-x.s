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
	pushq	%rsi
	.seh_pushreg %rsi
	subq	$48, %rsp
	.seh_stackalloc 48
	.seh_endprologue
	cmpq	$0, 16(%rdx)
	jle	.LBB1_8
# %bb.1:                                # %x_l9
	movq	%rdx, %rsi
	movq	8(%rdx), %rdx
	movq	(%rdx), %r8
	testq	%r8, %r8
	js	.LBB1_9
# %bb.2:                                # %x_l9
	cmpq	16(%rcx), %r8
	jge	.LBB1_9
# %bb.3:                                # %x_l11
	movq	8(%rcx), %rax
	movq	(%rax,%r8,8), %rax
	incq	%r8
	movq	%r8, (%rdx)
	cmpq	$103, %rax
	jne	.LBB1_7
# %bb.4:                                # %x_l17
	movq	%rsi, %rdx
	callq	x_fn_parse_5Fsum
	cmpq	$0, 16(%rsi)
	jle	.LBB1_10
# %bb.5:                                # %x_l21
	movq	8(%rsi), %rcx
	movq	(%rcx), %rdx
	incq	%rdx
	jo	.LBB1_11
# %bb.6:                                # %x_l25
	movq	%rdx, (%rcx)
.LBB1_7:                                # %common.ret
	.seh_startepilogue
	addq	$48, %rsp
	popq	%rsi
	.seh_endepilogue
	retq
.LBB1_9:                                # %x_l10
	leaq	.L.c2(%rip), %rax
	movq	%rax, 32(%rsp)
	leaq	.L.c3(%rip), %rcx
	leaq	.L.c4(%rip), %rdx
	movl	$13, %r8d
	movl	$17, %r9d
	callq	x_fault
.LBB1_8:                                # %x_l8
	leaq	.L.c2(%rip), %rax
	movq	%rax, 32(%rsp)
	leaq	.L.c3(%rip), %rcx
	leaq	.L.c4(%rip), %rdx
	movl	$12, %r8d
	movl	$17, %r9d
	callq	x_fault
.LBB1_10:                               # %x_l18
	leaq	.L.c2(%rip), %rax
	movq	%rax, 32(%rsp)
	leaq	.L.c3(%rip), %rcx
	leaq	.L.c4(%rip), %rdx
	movl	$17, %r8d
	movl	$9, %r9d
	callq	x_fault
.LBB1_11:                               # %x_l22
	leaq	.L.c2(%rip), %rax
	movq	%rax, 32(%rsp)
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
	pushq	%rsi
	.seh_pushreg %rsi
	pushq	%rdi
	.seh_pushreg %rdi
	pushq	%rbx
	.seh_pushreg %rbx
	subq	$48, %rsp
	.seh_stackalloc 48
	.seh_endprologue
	movq	%rdx, %rsi
	movq	%rcx, %rdi
	callq	x_fn_parse_5Ffactor
	cmpq	$0, 16(%rsi)
	jle	.LBB2_6
# %bb.1:
	movq	%rax, %rbx
	.p2align	4
.LBB2_2:                                # %x_l33
                                        # =>This Inner Loop Header: Depth=1
	movq	8(%rsi), %rax
	movq	(%rax), %rcx
	cmpq	16(%rdi), %rcx
	jge	.LBB2_3
# %bb.7:                                # %x_l45
                                        #   in Loop: Header=BB2_2 Depth=1
	testq	%rcx, %rcx
	js	.LBB2_10
# %bb.8:                                # %x_l47
                                        #   in Loop: Header=BB2_2 Depth=1
	movq	8(%rdi), %rdx
	cmpq	$102, (%rdx,%rcx,8)
	jne	.LBB2_3
# %bb.4:                                # %x_l41
                                        #   in Loop: Header=BB2_2 Depth=1
	incq	%rcx
	movq	%rcx, (%rax)
	movq	%rdi, %rcx
	movq	%rsi, %rdx
	callq	x_fn_parse_5Ffactor
	imulq	%rax, %rbx
	jo	.LBB2_9
# %bb.5:                                # %x_l43
                                        #   in Loop: Header=BB2_2 Depth=1
	cmpq	$0, 16(%rsi)
	jg	.LBB2_2
.LBB2_6:                                # %x_l32
	leaq	.L.c2(%rip), %rax
	movq	%rax, 32(%rsp)
	leaq	.L.c3(%rip), %rcx
	leaq	.L.c4(%rip), %rdx
	movl	$26, %r8d
	movl	$11, %r9d
	callq	x_fault
.LBB2_3:                                # %bb3
	movq	%rbx, %rax
	.seh_startepilogue
	addq	$48, %rsp
	popq	%rbx
	popq	%rdi
	popq	%rsi
	.seh_endepilogue
	retq
.LBB2_10:                               # %x_l46
	leaq	.L.c2(%rip), %rax
	movq	%rax, 32(%rsp)
	leaq	.L.c3(%rip), %rcx
	leaq	.L.c4(%rip), %rdx
	movl	$26, %r8d
	movl	$36, %r9d
	callq	x_fault
.LBB2_9:                                # %x_l42
	leaq	.L.c2(%rip), %rax
	movq	%rax, 32(%rsp)
	leaq	.L.c0(%rip), %rcx
	leaq	.L.c1(%rip), %rdx
	movl	$29, %r8d
	movl	$17, %r9d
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
	pushq	%rsi
	.seh_pushreg %rsi
	pushq	%rdi
	.seh_pushreg %rdi
	pushq	%rbx
	.seh_pushreg %rbx
	subq	$48, %rsp
	.seh_stackalloc 48
	.seh_endprologue
	movq	%rdx, %rsi
	movq	%rcx, %rdi
	callq	x_fn_parse_5Fterm
	cmpq	$0, 16(%rsi)
	jle	.LBB3_9
# %bb.1:
	movq	%rax, %rbx
	jmp	.LBB3_2
	.p2align	4
.LBB3_7:                                # %x_l61
                                        #   in Loop: Header=BB3_2 Depth=1
	incq	%rcx
	movq	%rcx, (%rax)
	movq	%rdi, %rcx
	movq	%rsi, %rdx
	callq	x_fn_parse_5Fterm
	addq	%rax, %rbx
	jo	.LBB3_13
.LBB3_8:                                # %bb6
                                        #   in Loop: Header=BB3_2 Depth=1
	cmpq	$0, 16(%rsi)
	jle	.LBB3_9
.LBB3_2:                                # %x_l49
                                        # =>This Inner Loop Header: Depth=1
	movq	8(%rsi), %rax
	movq	(%rax), %rcx
	cmpq	16(%rdi), %rcx
	jge	.LBB3_6
# %bb.3:                                # %x_l51
                                        #   in Loop: Header=BB3_2 Depth=1
	testq	%rcx, %rcx
	js	.LBB3_12
# %bb.4:                                # %x_l53
                                        #   in Loop: Header=BB3_2 Depth=1
	movq	8(%rdi), %rdx
	movq	(%rdx,%rcx,8), %rdx
	cmpq	$100, %rdx
	je	.LBB3_7
# %bb.5:                                # %x_l53
                                        #   in Loop: Header=BB3_2 Depth=1
	cmpq	$101, %rdx
	jne	.LBB3_6
# %bb.10:                               # %x_l71
                                        #   in Loop: Header=BB3_2 Depth=1
	incq	%rcx
	movq	%rcx, (%rax)
	movq	%rdi, %rcx
	movq	%rsi, %rdx
	callq	x_fn_parse_5Fterm
	subq	%rax, %rbx
	jno	.LBB3_8
# %bb.11:                               # %x_l72
	leaq	.L.c2(%rip), %rax
	movq	%rax, 32(%rsp)
	leaq	.L.c0(%rip), %rcx
	leaq	.L.c1(%rip), %rdx
	movl	$45, %r8d
	movl	$21, %r9d
	callq	x_fault
.LBB3_6:                                # %common.ret
	movq	%rbx, %rax
	.seh_startepilogue
	addq	$48, %rsp
	popq	%rbx
	popq	%rdi
	popq	%rsi
	.seh_endepilogue
	retq
.LBB3_12:                               # %x_l52
	leaq	.L.c2(%rip), %rax
	movq	%rax, 32(%rsp)
	leaq	.L.c3(%rip), %rcx
	leaq	.L.c4(%rip), %rdx
	movl	$37, %r8d
	movl	$21, %r9d
	callq	x_fault
.LBB3_9:                                # %x_l48
	leaq	.L.c2(%rip), %rax
	movq	%rax, 32(%rsp)
	leaq	.L.c3(%rip), %rcx
	leaq	.L.c4(%rip), %rdx
	movl	$36, %r8d
	movl	$11, %r9d
	callq	x_fault
.LBB3_13:                               # %x_l62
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
	subq	$232, %rsp
	.seh_stackalloc 232
	.seh_endprologue
	leaq	.L.c2(%rip), %rsi
	xorl	%edi, %edi
	movl	$54, %edx
	movl	$28, %r8d
	xorl	%ecx, %ecx
	movq	%rsi, %r9
	callq	x_arg
	movq	%rax, %rcx
	callq	x_fn_parse_5Fi64
	movq	%rax, %rbx
	movq	$103, 48(%rsp)
	movq	$103, 56(%rsp)
	movq	$1, 64(%rsp)
	movq	$100, 72(%rsp)
	movq	$2, 80(%rsp)
	movq	$104, 88(%rsp)
	movq	$102, 96(%rsp)
	movq	$4, 104(%rsp)
	movq	$101, 112(%rsp)
	movq	$103, 120(%rsp)
	movq	$5, 128(%rsp)
	movq	$100, 136(%rsp)
	movq	$6, 144(%rsp)
	movq	$104, 152(%rsp)
	movq	$104, 160(%rsp)
	movq	$102, 168(%rsp)
	movq	$103, 176(%rsp)
	movq	$7, 184(%rsp)
	movq	$100, 192(%rsp)
	movq	$8, 200(%rsp)
	movq	$102, 208(%rsp)
	movq	$9, 216(%rsp)
	movq	$104, 224(%rsp)
	leaq	48(%rsp), %rdx
	movl	$23, %ecx
	callq	x_i64_array_new
	testq	%rbx, %rbx
	jle	.LBB4_7
# %bb.1:                                # %bb2.lr.ph
	movq	%rax, %r14
	xorl	%edi, %edi
	movabsq	$2049638230412172402, %r12      # imm = 0x1C71C71C71C71C72
	leaq	40(%rsp), %r15
	.p2align	4
.LBB4_3:                                # %bb2
                                        # =>This Inner Loop Header: Depth=1
	cmpq	$2, 16(%r14)
	jle	.LBB4_8
# %bb.4:                                # %x_l86
                                        #   in Loop: Header=BB4_3 Depth=1
	movq	8(%r14), %r8
	movq	16(%r8), %rcx
	movq	%rcx, %rax
	imulq	%r12
	movq	%rdx, %rax
	shrq	$63, %rax
	addq	%rdx, %rax
	leaq	(%rax,%rax,8), %rax
	negq	%rax
	addq	%rcx, %rax
	incq	%rax
	movq	%rax, 16(%r8)
	cmpq	$17, 16(%r14)
	jle	.LBB4_9
# %bb.5:                                # %x_l99
                                        #   in Loop: Header=BB4_3 Depth=1
	movq	8(%r14), %r8
	movq	136(%r8), %rcx
	movq	%rcx, %rax
	imulq	%r12
	movq	%rdx, %rax
	shrq	$63, %rax
	addq	%rdx, %rax
	leaq	(%rax,%rax,8), %rax
	negq	%rax
	addq	%rcx, %rax
	incq	%rax
	movq	%rax, 136(%r8)
	movq	$0, 40(%rsp)
	movl	$1, %ecx
	movq	%r15, %rdx
	callq	x_i64_array_new
	movq	%r14, %rcx
	movq	%rax, %rdx
	callq	x_fn_parse_5Fsum
	addq	%rax, %rdi
	jo	.LBB4_6
# %bb.2:                                # %bb1
                                        #   in Loop: Header=BB4_3 Depth=1
	decq	%rbx
	jne	.LBB4_3
.LBB4_7:                                # %bb3
	movq	%rdi, %rcx
	callq	x_print_i64
	xorl	%eax, %eax
	.seh_startepilogue
	addq	$232, %rsp
	popq	%rbx
	popq	%rdi
	popq	%rsi
	popq	%r12
	popq	%r14
	popq	%r15
	.seh_endepilogue
	retq
.LBB4_8:                                # %x_l74
	movq	%rsi, 32(%rsp)
	leaq	.L.c3(%rip), %rcx
	leaq	.L.c4(%rip), %rdx
	movl	$59, %r8d
	movl	$9, %r9d
	callq	x_fault
.LBB4_9:                                # %x_l87
	movq	%rsi, 32(%rsp)
	leaq	.L.c3(%rip), %rcx
	leaq	.L.c4(%rip), %rdx
	movl	$60, %r8d
	movl	$9, %r9d
	callq	x_fault
.LBB4_6:                                # %x_l100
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

.L.c3:                                  # @.c3
	.asciz	"X-INDEX-BOUNDS"

.L.c4:                                  # @.c4
	.asciz	"array index is out of range"

	.addrsig
