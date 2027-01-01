	.def	@feat.00;
	.scl	3;
	.type	0;
	.endef
	.globl	@feat.00
@feat.00 = 0
	.file	"byte_scan.ll"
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
	pushq	%r12
	.seh_pushreg %r12
	pushq	%rsi
	.seh_pushreg %rsi
	pushq	%rdi
	.seh_pushreg %rdi
	pushq	%rbx
	.seh_pushreg %rbx
	subq	$40, %rsp
	.seh_stackalloc 40
	.seh_endprologue
	leaq	.L.c2(%rip), %rsi
	movl	$12, %edx
	movl	$28, %r8d
	xorl	%ecx, %ecx
	movq	%rsi, %r9
	callq	x_arg
	movq	%rax, %rcx
	callq	x_fn_parse_5Fi64
	movq	%rax, %rdi
	xorl	%ecx, %ecx
	xorl	%edx, %edx
	callq	x_i64_array_new
	movq	%rax, %rbx
	movl	$256, %r15d                     # imm = 0x100
	movl	$11, %r14d
	movabsq	$367465021388636487, %r12       # imm = 0x5197F7D73404147
	.p2align	4
.LBB1_1:                                # %x_l16
                                        # =>This Inner Loop Header: Depth=1
	movq	%r14, %rax
	mulq	%r12
	movq	%r14, %rax
	subq	%rdx, %rax
	shrq	%rax
	addq	%rdx, %rax
	shrq	$7, %rax
	imulq	$251, %rax, %rax
	movq	%r14, %rdx
	subq	%rax, %rdx
	movq	%rbx, %rcx
	callq	x_i64_array_push
	addq	$37, %r14
	decq	%r15
	jne	.LBB1_1
# %bb.2:                                # %bb4.preheader
	testq	%rdi, %rdi
	jle	.LBB1_3
# %bb.4:                                # %bb7.preheader.lr.ph
	movq	16(%rbx), %rax
	xorl	%ecx, %ecx
	xorl	%edx, %edx
	jmp	.LBB1_5
	.p2align	4
.LBB1_15:                               # %x_l27
                                        #   in Loop: Header=BB1_5 Depth=1
	incq	%rdx
	cmpq	%rdi, %rdx
	je	.LBB1_16
.LBB1_5:                                # %bb7.preheader
                                        # =>This Loop Header: Depth=1
                                        #     Child Loop BB1_11 Depth 2
	testq	%rax, %rax
	jle	.LBB1_19
# %bb.6:                                # %x_l20.peel
                                        #   in Loop: Header=BB1_5 Depth=1
	movq	8(%rbx), %r8
	movq	(%r8), %r9
	testb	$1, %r9b
	jne	.LBB1_7
# %bb.9:                                # %bb10.peel
                                        #   in Loop: Header=BB1_5 Depth=1
	addq	%r9, %rcx
	jno	.LBB1_10
	jmp	.LBB1_14
	.p2align	4
.LBB1_7:                                # %bb11.peel
                                        #   in Loop: Header=BB1_5 Depth=1
	subq	%r9, %rcx
	jo	.LBB1_8
.LBB1_10:                               # %bb8.peel.next
                                        #   in Loop: Header=BB1_5 Depth=1
	movl	$1, %r9d
	jmp	.LBB1_11
	.p2align	4
.LBB1_17:                               # %bb11
                                        #   in Loop: Header=BB1_11 Depth=2
	subq	%r10, %rcx
	jo	.LBB1_8
.LBB1_18:                               # %x_l33
                                        #   in Loop: Header=BB1_11 Depth=2
	incq	%r9
	cmpq	$256, %r9                       # imm = 0x100
	je	.LBB1_15
.LBB1_11:                               # %bb8
                                        #   Parent Loop BB1_5 Depth=1
                                        # =>  This Inner Loop Header: Depth=2
	cmpq	%r9, %rax
	je	.LBB1_19
# %bb.12:                               # %x_l20
                                        #   in Loop: Header=BB1_11 Depth=2
	movq	(%r8,%r9,8), %r10
	testb	$1, %r10b
	jne	.LBB1_17
# %bb.13:                               # %bb10
                                        #   in Loop: Header=BB1_11 Depth=2
	addq	%r10, %rcx
	jno	.LBB1_18
.LBB1_14:                               # %x_l28
	movq	%rsi, 32(%rsp)
	leaq	.L.c0(%rip), %rcx
	leaq	.L.c1(%rip), %rdx
	movl	$26, %r8d
	movl	$25, %r9d
	callq	x_fault
.LBB1_3:
	xorl	%ecx, %ecx
.LBB1_16:                               # %bb6
	callq	x_print_i64
	xorl	%eax, %eax
	.seh_startepilogue
	addq	$40, %rsp
	popq	%rbx
	popq	%rdi
	popq	%rsi
	popq	%r12
	popq	%r14
	popq	%r15
	.seh_endepilogue
	retq
.LBB1_19:                               # %x_l19
	movq	%rsi, 32(%rsp)
	leaq	.L.c5(%rip), %rcx
	leaq	.L.c6(%rip), %rdx
	movl	$24, %r8d
	movl	$21, %r9d
	callq	x_fault
.LBB1_8:                                # %x_l30
	movq	%rsi, 32(%rsp)
	leaq	.L.c0(%rip), %rcx
	leaq	.L.c1(%rip), %rdx
	movl	$28, %r8d
	movl	$25, %r9d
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
	.asciz	"benchmarks/perf/byte_scan.x"

.L.c5:                                  # @.c5
	.asciz	"X-INDEX-BOUNDS"

.L.c6:                                  # @.c6
	.asciz	"array index is out of range"

	.addrsig
