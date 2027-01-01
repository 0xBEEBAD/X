	.def	@feat.00;
	.scl	3;
	.type	0;
	.endef
	.globl	@feat.00
@feat.00 = 0
	.file	"int_accum.c"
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
	pushq	%rsi
	.seh_pushreg %rsi
	subq	$32, %rsp
	.seh_stackalloc 32
	.seh_endprologue
	movl	$2, %esi
	cmpl	$2, %ecx
	jl	.LBB0_11
# %bb.1:
	movq	8(%rdx), %rax
	movzbl	(%rax), %ecx
	xorl	%esi, %esi
	testb	%cl, %cl
	je	.LBB0_9
# %bb.2:
	incq	%rax
	xorl	%edx, %edx
	.p2align	4
.LBB0_3:                                # =>This Inner Loop Header: Depth=1
	movsbq	%cl, %r8
	leaq	(%rdx,%rdx,4), %r9
	leaq	(%r8,%r9,2), %rdx
	addq	$-48, %rdx
	movzbl	(%rax), %ecx
	incq	%rax
	testb	%cl, %cl
	jne	.LBB0_3
# %bb.4:
	testq	%rdx, %rdx
	jle	.LBB0_9
# %bb.5:
	leaq	(%r8,%r9,2), %rax
	movl	$48, %ecx
	xorl	%edx, %edx
	.p2align	4
.LBB0_6:                                # =>This Inner Loop Header: Depth=1
	movq	%rdx, %r8
	leaq	-47(%rcx), %rdx
	addq	%r8, %rdx
	jo	.LBB0_12
# %bb.7:                                #   in Loop: Header=BB0_6 Depth=1
	incq	%rcx
	cmpq	%rcx, %rax
	jne	.LBB0_6
	jmp	.LBB0_10
.LBB0_9:
	xorl	%edx, %edx
.LBB0_10:
	leaq	"??_C@_05IBFPJDFI@?$CFlld?6?$AA@"(%rip), %rcx
	callq	printf
.LBB0_11:
	movl	%esi, %eax
	.seh_startepilogue
	addq	$32, %rsp
	popq	%rsi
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
	movl	$1, %esi
	jmp	.LBB0_11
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
	.section	.rdata,"dr",discard,"??_C@_0DC@IHOLLJFL@error?$FLX?9ARITH?9OVERFLOW?$FN?3?5i64?5ari@"
	.globl	"??_C@_0DC@IHOLLJFL@error?$FLX?9ARITH?9OVERFLOW?$FN?3?5i64?5ari@" # @"??_C@_0DC@IHOLLJFL@error?$FLX?9ARITH?9OVERFLOW?$FN?3?5i64?5ari@"
"??_C@_0DC@IHOLLJFL@error?$FLX?9ARITH?9OVERFLOW?$FN?3?5i64?5ari@":
	.asciz	"error[X-ARITH-OVERFLOW]: i64 arithmetic overflow\n"

	.section	.rdata,"dr",discard,"??_C@_05IBFPJDFI@?$CFlld?6?$AA@"
	.globl	"??_C@_05IBFPJDFI@?$CFlld?6?$AA@" # @"??_C@_05IBFPJDFI@?$CFlld?6?$AA@"
"??_C@_05IBFPJDFI@?$CFlld?6?$AA@":
	.asciz	"%lld\n"

	.lcomm	__local_stdio_printf_options._OptionsStorage,8,8 # @__local_stdio_printf_options._OptionsStorage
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
