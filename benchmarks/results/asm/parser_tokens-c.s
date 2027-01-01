	.def	@feat.00;
	.scl	3;
	.type	0;
	.endef
	.globl	@feat.00
@feat.00 = 0
	.file	"parser_tokens.c"
	.def	main;
	.scl	2;
	.type	32;
	.endef
	.text
	.globl	main                            # -- Begin function main
	.p2align	4
main:                                   # @main
.seh_proc main
# %bb.0:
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
	subq	$240, %rsp
	.seh_stackalloc 240
	.seh_endprologue
	movl	$2, %eax
	cmpl	$2, %ecx
	jl	.LBB0_11
# %bb.1:
	movq	8(%rdx), %rax
	movzbl	(%rax), %ecx
	testb	%cl, %cl
	je	.LBB0_8
# %bb.2:
	incq	%rax
	xorl	%esi, %esi
	.p2align	4
.LBB0_3:                                # =>This Inner Loop Header: Depth=1
	movsbq	%cl, %rdi
	leaq	(%rsi,%rsi,4), %rbx
	leaq	(%rdi,%rbx,2), %rsi
	addq	$-48, %rsi
	movzbl	(%rax), %ecx
	incq	%rax
	testb	%cl, %cl
	jne	.LBB0_3
# %bb.4:
	leaq	.L__const.main.tokens(%rip), %rdx
	leaq	48(%rsp), %rcx
	movl	$184, %r8d
	callq	memcpy
	testq	%rsi, %rsi
	jle	.LBB0_9
# %bb.5:
	leaq	(%rdi,%rbx,2), %rbx
	addq	$-48, %rbx
	xorl	%eax, %eax
	movabsq	$2049638230412172402, %r14      # imm = 0x1C71C71C71C71C72
	leaq	48(%rsp), %rsi
	leaq	40(%rsp), %rdi
	.p2align	4
.LBB0_6:                                # =>This Inner Loop Header: Depth=1
	movq	%rax, %r15
	movq	64(%rsp), %rcx
	movq	184(%rsp), %r8
	movq	%rcx, %rax
	imulq	%r14
	movq	%rdx, %rax
	shrq	$63, %rax
	addq	%rdx, %rax
	leaq	(%rax,%rax,8), %rax
	negq	%rax
	addq	%rcx, %rax
	incq	%rax
	movq	%rax, 64(%rsp)
	movq	%r8, %rax
	imulq	%r14
	movq	%rdx, %rax
	shrq	$63, %rax
	addq	%rdx, %rax
	leaq	(%rax,%rax,8), %rax
	negq	%rax
	addq	%r8, %rax
	incq	%rax
	movq	%rax, 184(%rsp)
	movq	$0, 40(%rsp)
	movq	%rsi, %rcx
	movq	%rdi, %rdx
	callq	parse_sum
	addq	%r15, %rax
	jo	.LBB0_12
# %bb.7:                                #   in Loop: Header=BB0_6 Depth=1
	decq	%rbx
	jne	.LBB0_6
	jmp	.LBB0_10
.LBB0_8:
	leaq	.L__const.main.tokens(%rip), %rdx
	leaq	48(%rsp), %rcx
	movl	$184, %r8d
	callq	memcpy
.LBB0_9:
	xorl	%eax, %eax
.LBB0_10:
	leaq	"??_C@_05IBFPJDFI@?$CFlld?6?$AA@"(%rip), %rcx
	movq	%rax, %rdx
	callq	printf
	xorl	%eax, %eax
.LBB0_11:
	.seh_startepilogue
	addq	$240, %rsp
	popq	%rbx
	popq	%rdi
	popq	%rsi
	popq	%r14
	popq	%r15
	.seh_endepilogue
	retq
.LBB0_12:
	movl	$2, %ecx
	callq	__acrt_iob_func
	leaq	"??_C@_0DC@IHOLLJFL@error?$FLX?9ARITH?9OVERFLOW?$FN?3?5i64?5ari@"(%rip), %rcx
	movl	$49, %edx
	movl	$1, %r8d
	movq	%rax, %r9
	callq	fwrite
	movl	$1, %ecx
	callq	exit
	int3
	.seh_endproc
                                        # -- End function
	.def	parse_sum;
	.scl	3;
	.type	32;
	.endef
	.p2align	4                               # -- Begin function parse_sum
parse_sum:                              # @parse_sum
.seh_proc parse_sum
# %bb.0:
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
	movq	%rdx, %rsi
	movq	%rcx, %rdi
	movq	(%rdx), %rax
	movq	(%rcx,%rax,8), %rbx
	cmpq	$103, %rbx
	jne	.LBB1_2
# %bb.1:
	incq	%rax
	movq	%rax, (%rsi)
	movq	%rdi, %rcx
	movq	%rsi, %rdx
	callq	parse_sum
	movq	%rax, %rbx
	movq	(%rsi), %rax
.LBB1_2:
	leaq	1(%rax), %rcx
	movq	%rcx, (%rsi)
	cmpq	$21, %rax
	jg	.LBB1_30
	.p2align	4
.LBB1_3:                                # =>This Inner Loop Header: Depth=1
	cmpq	$102, (%rdi,%rcx,8)
	jne	.LBB1_8
# %bb.4:                                #   in Loop: Header=BB1_3 Depth=1
	leaq	1(%rcx), %rdx
	movq	%rdx, (%rsi)
	movq	8(%rdi,%rcx,8), %rax
	cmpq	$103, %rax
	jne	.LBB1_6
# %bb.5:                                #   in Loop: Header=BB1_3 Depth=1
	addq	$2, %rcx
	movq	%rcx, (%rsi)
	movq	%rdi, %rcx
	movq	%rsi, %rdx
	callq	parse_sum
	movq	(%rsi), %rdx
.LBB1_6:                                #   in Loop: Header=BB1_3 Depth=1
	leaq	1(%rdx), %rcx
	movq	%rcx, (%rsi)
	imulq	%rax, %rbx
	jo	.LBB1_19
# %bb.7:                                #   in Loop: Header=BB1_3 Depth=1
	cmpq	$22, %rdx
	jl	.LBB1_3
.LBB1_30:
	movq	%rbx, %rax
	.seh_startepilogue
	addq	$40, %rsp
	popq	%rbx
	popq	%rdi
	popq	%rsi
	popq	%r14
	.seh_endepilogue
	retq
	.p2align	4
.LBB1_28:                               #   in Loop: Header=BB1_8 Depth=1
	subq	%r14, %rbx
	jo	.LBB1_19
.LBB1_29:                               #   in Loop: Header=BB1_8 Depth=1
	cmpq	$23, %rcx
	jge	.LBB1_30
.LBB1_8:                                # =>This Loop Header: Depth=1
                                        #     Child Loop BB1_13 Depth 2
                                        #     Child Loop BB1_23 Depth 2
	movq	(%rdi,%rcx,8), %rax
	cmpq	$101, %rax
	je	.LBB1_20
# %bb.9:                                #   in Loop: Header=BB1_8 Depth=1
	cmpq	$100, %rax
	jne	.LBB1_30
# %bb.10:                               #   in Loop: Header=BB1_8 Depth=1
	leaq	1(%rcx), %rax
	movq	%rax, (%rsi)
	movq	8(%rdi,%rcx,8), %r14
	cmpq	$103, %r14
	jne	.LBB1_12
# %bb.11:                               #   in Loop: Header=BB1_8 Depth=1
	addq	$2, %rcx
	movq	%rcx, (%rsi)
	movq	%rdi, %rcx
	movq	%rsi, %rdx
	callq	parse_sum
	movq	%rax, %r14
	movq	(%rsi), %rax
.LBB1_12:                               #   in Loop: Header=BB1_8 Depth=1
	leaq	1(%rax), %rcx
	movq	%rcx, (%rsi)
	cmpq	$21, %rax
	jg	.LBB1_18
	.p2align	4
.LBB1_13:                               #   Parent Loop BB1_8 Depth=1
                                        # =>  This Inner Loop Header: Depth=2
	cmpq	$102, (%rdi,%rcx,8)
	jne	.LBB1_18
# %bb.14:                               #   in Loop: Header=BB1_13 Depth=2
	leaq	1(%rcx), %rdx
	movq	%rdx, (%rsi)
	movq	8(%rdi,%rcx,8), %rax
	cmpq	$103, %rax
	jne	.LBB1_16
# %bb.15:                               #   in Loop: Header=BB1_13 Depth=2
	addq	$2, %rcx
	movq	%rcx, (%rsi)
	movq	%rdi, %rcx
	movq	%rsi, %rdx
	callq	parse_sum
	movq	(%rsi), %rdx
.LBB1_16:                               #   in Loop: Header=BB1_13 Depth=2
	leaq	1(%rdx), %rcx
	movq	%rcx, (%rsi)
	imulq	%rax, %r14
	jo	.LBB1_19
# %bb.17:                               #   in Loop: Header=BB1_13 Depth=2
	cmpq	$22, %rdx
	jl	.LBB1_13
.LBB1_18:                               #   in Loop: Header=BB1_8 Depth=1
	addq	%r14, %rbx
	jno	.LBB1_29
	jmp	.LBB1_19
	.p2align	4
.LBB1_20:                               #   in Loop: Header=BB1_8 Depth=1
	leaq	1(%rcx), %rax
	movq	%rax, (%rsi)
	movq	8(%rdi,%rcx,8), %r14
	cmpq	$103, %r14
	jne	.LBB1_22
# %bb.21:                               #   in Loop: Header=BB1_8 Depth=1
	addq	$2, %rcx
	movq	%rcx, (%rsi)
	movq	%rdi, %rcx
	movq	%rsi, %rdx
	callq	parse_sum
	movq	%rax, %r14
	movq	(%rsi), %rax
.LBB1_22:                               #   in Loop: Header=BB1_8 Depth=1
	leaq	1(%rax), %rcx
	movq	%rcx, (%rsi)
	cmpq	$21, %rax
	jg	.LBB1_28
	.p2align	4
.LBB1_23:                               #   Parent Loop BB1_8 Depth=1
                                        # =>  This Inner Loop Header: Depth=2
	cmpq	$102, (%rdi,%rcx,8)
	jne	.LBB1_28
# %bb.24:                               #   in Loop: Header=BB1_23 Depth=2
	leaq	1(%rcx), %rdx
	movq	%rdx, (%rsi)
	movq	8(%rdi,%rcx,8), %rax
	cmpq	$103, %rax
	jne	.LBB1_26
# %bb.25:                               #   in Loop: Header=BB1_23 Depth=2
	addq	$2, %rcx
	movq	%rcx, (%rsi)
	movq	%rdi, %rcx
	movq	%rsi, %rdx
	callq	parse_sum
	movq	(%rsi), %rdx
.LBB1_26:                               #   in Loop: Header=BB1_23 Depth=2
	leaq	1(%rdx), %rcx
	movq	%rcx, (%rsi)
	imulq	%rax, %r14
	jo	.LBB1_19
# %bb.27:                               #   in Loop: Header=BB1_23 Depth=2
	cmpq	$22, %rdx
	jl	.LBB1_23
	jmp	.LBB1_28
.LBB1_19:
	movl	$2, %ecx
	callq	__acrt_iob_func
	leaq	"??_C@_0DC@IHOLLJFL@error?$FLX?9ARITH?9OVERFLOW?$FN?3?5i64?5ari@"(%rip), %rcx
	movl	$49, %edx
	movl	$1, %r8d
	movq	%rax, %r9
	callq	fwrite
	movl	$1, %ecx
	callq	exit
	int3
	.seh_endproc
                                        # -- End function
	.def	printf;
	.scl	2;
	.type	32;
	.endef
	.section	.text,"xr",discard,printf
	.globl	printf                          # -- Begin function printf
	.p2align	4
printf:                                 # @printf
.seh_proc printf
# %bb.0:
	pushq	%rsi
	.seh_pushreg %rsi
	pushq	%rdi
	.seh_pushreg %rdi
	pushq	%rbx
	.seh_pushreg %rbx
	subq	$48, %rsp
	.seh_stackalloc 48
	.seh_endprologue
	movq	%rcx, %rsi
	movq	%rdx, 88(%rsp)
	movq	%r8, 96(%rsp)
	movq	%r9, 104(%rsp)
	leaq	88(%rsp), %rbx
	movq	%rbx, 40(%rsp)
	movl	$1, %ecx
	callq	__acrt_iob_func
	movq	%rax, %rdi
	callq	__local_stdio_printf_options
	movq	(%rax), %rcx
	movq	%rbx, 32(%rsp)
	movq	%rdi, %rdx
	movq	%rsi, %r8
	xorl	%r9d, %r9d
	callq	__stdio_common_vfprintf
	nop
	.seh_startepilogue
	addq	$48, %rsp
	popq	%rbx
	popq	%rdi
	popq	%rsi
	.seh_endepilogue
	retq
	.seh_endproc
                                        # -- End function
	.def	__local_stdio_printf_options;
	.scl	2;
	.type	32;
	.endef
	.section	.text,"xr",discard,__local_stdio_printf_options
	.globl	__local_stdio_printf_options    # -- Begin function __local_stdio_printf_options
	.p2align	4
__local_stdio_printf_options:           # @__local_stdio_printf_options
# %bb.0:
	leaq	__local_stdio_printf_options._OptionsStorage(%rip), %rax
	retq
                                        # -- End function
	.section	.rdata,"dr"
	.p2align	4, 0x0                          # @__const.main.tokens
.L__const.main.tokens:
	.quad	103                             # 0x67
	.quad	103                             # 0x67
	.quad	1                               # 0x1
	.quad	100                             # 0x64
	.quad	2                               # 0x2
	.quad	104                             # 0x68
	.quad	102                             # 0x66
	.quad	4                               # 0x4
	.quad	101                             # 0x65
	.quad	103                             # 0x67
	.quad	5                               # 0x5
	.quad	100                             # 0x64
	.quad	6                               # 0x6
	.quad	104                             # 0x68
	.quad	104                             # 0x68
	.quad	102                             # 0x66
	.quad	103                             # 0x67
	.quad	7                               # 0x7
	.quad	100                             # 0x64
	.quad	8                               # 0x8
	.quad	102                             # 0x66
	.quad	9                               # 0x9
	.quad	104                             # 0x68

	.section	.rdata,"dr",discard,"??_C@_05IBFPJDFI@?$CFlld?6?$AA@"
	.globl	"??_C@_05IBFPJDFI@?$CFlld?6?$AA@" # @"??_C@_05IBFPJDFI@?$CFlld?6?$AA@"
"??_C@_05IBFPJDFI@?$CFlld?6?$AA@":
	.asciz	"%lld\n"

	.lcomm	__local_stdio_printf_options._OptionsStorage,8,8 # @__local_stdio_printf_options._OptionsStorage
	.section	.rdata,"dr",discard,"??_C@_0DC@IHOLLJFL@error?$FLX?9ARITH?9OVERFLOW?$FN?3?5i64?5ari@"
	.globl	"??_C@_0DC@IHOLLJFL@error?$FLX?9ARITH?9OVERFLOW?$FN?3?5i64?5ari@" # @"??_C@_0DC@IHOLLJFL@error?$FLX?9ARITH?9OVERFLOW?$FN?3?5i64?5ari@"
"??_C@_0DC@IHOLLJFL@error?$FLX?9ARITH?9OVERFLOW?$FN?3?5i64?5ari@":
	.asciz	"error[X-ARITH-OVERFLOW]: i64 arithmetic overflow\n"

	.section	.debug$S,"dr"
	.p2align	2, 0x0
	.long	4                               # Debug section magic
	.long	241
	.long	.Ltmp1-.Ltmp0                   # Subsection size
.Ltmp0:
	.short	.Ltmp3-.Ltmp2                   # Record length
.Ltmp2:
	.short	4353                            # Record kind: S_OBJNAME
	.long	0                               # Signature
	.byte	0                               # Object name
	.p2align	2, 0x0
.Ltmp3:
	.short	.Ltmp5-.Ltmp4                   # Record length
.Ltmp4:
	.short	4412                            # Record kind: S_COMPILE3
	.long	0                               # Flags and language
	.short	208                             # CPUType
	.short	22                              # Frontend version
	.short	1
	.short	8
	.short	0
	.short	22018                           # Backend version
	.short	0
	.short	0
	.short	0
	.asciz	"clang version 22.1.8 (https://github.com/llvm/llvm-project ca7933e47d3a3451d81e72ac174dcb5aa28b59d1)" # Null-terminated compiler version string
	.p2align	2, 0x0
.Ltmp5:
.Ltmp1:
	.p2align	2, 0x0
	.addrsig
	.addrsig_sym __local_stdio_printf_options._OptionsStorage
