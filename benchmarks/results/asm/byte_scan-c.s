	.def	@feat.00;
	.scl	3;
	.type	0;
	.endef
	.globl	@feat.00
@feat.00 = 0
	.file	"byte_scan.c"
	.def	main;
	.scl	2;
	.type	32;
	.endef
	.globl	__xmm@00000000000000000000000000010000 # -- Begin function main
	.section	.rdata,"dr",discard,__xmm@00000000000000000000000000010000
	.p2align	4, 0x0
__xmm@00000000000000000000000000010000:
	.short	0                               # 0x0
	.short	1                               # 0x1
	.zero	2
	.zero	2
	.zero	2
	.zero	2
	.zero	2
	.zero	2
	.globl	__xmm@00000000000000000000000000250025
	.section	.rdata,"dr",discard,__xmm@00000000000000000000000000250025
	.p2align	4, 0x0
__xmm@00000000000000000000000000250025:
	.short	37                              # 0x25
	.short	37                              # 0x25
	.zero	2
	.zero	2
	.zero	2
	.zero	2
	.zero	2
	.zero	2
	.globl	__xmm@000000000000000000000000000b000b
	.section	.rdata,"dr",discard,__xmm@000000000000000000000000000b000b
	.p2align	4, 0x0
__xmm@000000000000000000000000000b000b:
	.short	11                              # 0xb
	.short	11                              # 0xb
	.zero	2
	.zero	2
	.zero	2
	.zero	2
	.zero	2
	.zero	2
	.globl	__xmm@00000000000000000000000000550055
	.section	.rdata,"dr",discard,__xmm@00000000000000000000000000550055
	.p2align	4, 0x0
__xmm@00000000000000000000000000550055:
	.short	85                              # 0x55
	.short	85                              # 0x55
	.zero	2
	.zero	2
	.zero	2
	.zero	2
	.zero	2
	.zero	2
	.globl	__xmm@828d828d828d828d828d828d828d828d
	.section	.rdata,"dr",discard,__xmm@828d828d828d828d828d828d828d828d
	.p2align	4, 0x0
__xmm@828d828d828d828d828d828d828d828d:
	.short	33421                           # 0x828d
	.short	33421                           # 0x828d
	.short	33421                           # 0x828d
	.short	33421                           # 0x828d
	.short	33421                           # 0x828d
	.short	33421                           # 0x828d
	.short	33421                           # 0x828d
	.short	33421                           # 0x828d
	.globl	__xmm@00fb00fb00fb00fb00fb00fb00fb00fb
	.section	.rdata,"dr",discard,__xmm@00fb00fb00fb00fb00fb00fb00fb00fb
	.p2align	4, 0x0
__xmm@00fb00fb00fb00fb00fb00fb00fb00fb:
	.short	251                             # 0xfb
	.short	251                             # 0xfb
	.short	251                             # 0xfb
	.short	251                             # 0xfb
	.short	251                             # 0xfb
	.short	251                             # 0xfb
	.short	251                             # 0xfb
	.short	251                             # 0xfb
	.globl	__xmm@00000000000000000000000000040004
	.section	.rdata,"dr",discard,__xmm@00000000000000000000000000040004
	.p2align	4, 0x0
__xmm@00000000000000000000000000040004:
	.short	4                               # 0x4
	.short	4                               # 0x4
	.zero	2
	.zero	2
	.zero	2
	.zero	2
	.zero	2
	.zero	2
	.text
	.globl	main
	.p2align	4
main:                                   # @main
.seh_proc main
# %bb.0:
	subq	$2168, %rsp                     # imm = 0x878
	.seh_stackalloc 2168
	movdqa	%xmm10, 2144(%rsp)              # 16-byte Spill
	.seh_savexmm %xmm10, 2144
	movdqa	%xmm9, 2128(%rsp)               # 16-byte Spill
	.seh_savexmm %xmm9, 2128
	movdqa	%xmm8, 2112(%rsp)               # 16-byte Spill
	.seh_savexmm %xmm8, 2112
	movdqa	%xmm7, 2096(%rsp)               # 16-byte Spill
	.seh_savexmm %xmm7, 2096
	movdqa	%xmm6, 2080(%rsp)               # 16-byte Spill
	.seh_savexmm %xmm6, 2080
	.seh_endprologue
	movl	$2, %eax
	cmpl	$2, %ecx
	jl	.LBB0_17
# %bb.1:
	movq	8(%rdx), %rcx
	movzbl	(%rcx), %edx
	testb	%dl, %dl
	je	.LBB0_2
# %bb.3:
	incq	%rcx
	xorl	%eax, %eax
	.p2align	4
.LBB0_4:                                # =>This Inner Loop Header: Depth=1
	movsbq	%dl, %rdx
	leaq	(%rax,%rax,4), %rax
	leaq	(%rdx,%rax,2), %rax
	addq	$-48, %rax
	movzbl	(%rcx), %edx
	incq	%rcx
	testb	%dl, %dl
	jne	.LBB0_4
	jmp	.LBB0_5
.LBB0_2:
	xorl	%eax, %eax
.LBB0_5:
	movd	__xmm@00000000000000000000000000010000(%rip), %xmm0 # xmm0 = [0,1,0,0,0,0,0,0]
	xorl	%ecx, %ecx
	movdqa	__xmm@00000000000000000000000000250025(%rip), %xmm1 # xmm1 = [37,37,u,u,u,u,u,u]
	movdqa	__xmm@000000000000000000000000000b000b(%rip), %xmm2 # xmm2 = [11,11,u,u,u,u,u,u]
	movdqa	__xmm@00000000000000000000000000550055(%rip), %xmm3 # xmm3 = [85,85,u,u,u,u,u,u]
	movdqa	__xmm@828d828d828d828d828d828d828d828d(%rip), %xmm4 # xmm4 = [33421,33421,33421,33421,33421,33421,33421,33421]
	movdqa	__xmm@00fb00fb00fb00fb00fb00fb00fb00fb(%rip), %xmm5 # xmm5 = [251,251,251,251,251,251,251,251]
	pxor	%xmm6, %xmm6
	movdqa	__xmm@00000000000000000000000000040004(%rip), %xmm7 # xmm7 = [4,4,u,u,u,u,u,u]
	.p2align	4
.LBB0_6:                                # =>This Inner Loop Header: Depth=1
	movdqa	%xmm0, %xmm8
	pmullw	%xmm1, %xmm8
	movdqa	%xmm8, %xmm9
	paddw	%xmm2, %xmm9
	paddw	%xmm3, %xmm8
	movdqa	%xmm9, %xmm10
	pmulhuw	%xmm4, %xmm10
	psrlw	$7, %xmm10
	pmullw	%xmm5, %xmm10
	psubw	%xmm10, %xmm9
	movdqa	%xmm8, %xmm10
	pmulhuw	%xmm4, %xmm10
	psrlw	$7, %xmm10
	pmullw	%xmm5, %xmm10
	psubw	%xmm10, %xmm8
	punpcklwd	%xmm6, %xmm9            # xmm9 = xmm9[0],xmm6[0],xmm9[1],xmm6[1],xmm9[2],xmm6[2],xmm9[3],xmm6[3]
	punpckldq	%xmm6, %xmm9            # xmm9 = xmm9[0],xmm6[0],xmm9[1],xmm6[1]
	punpcklwd	%xmm6, %xmm8            # xmm8 = xmm8[0],xmm6[0],xmm8[1],xmm6[1],xmm8[2],xmm6[2],xmm8[3],xmm6[3]
	punpckldq	%xmm6, %xmm8            # xmm8 = xmm8[0],xmm6[0],xmm8[1],xmm6[1]
	movdqa	%xmm9, 32(%rsp,%rcx,8)
	movdqa	%xmm8, 48(%rsp,%rcx,8)
	addq	$4, %rcx
	paddw	%xmm7, %xmm0
	cmpq	$256, %rcx                      # imm = 0x100
	jne	.LBB0_6
# %bb.7:
	xorl	%edx, %edx
	testq	%rax, %rax
	jle	.LBB0_16
# %bb.8:
	xorl	%ecx, %ecx
.LBB0_9:                                # =>This Loop Header: Depth=1
                                        #     Child Loop BB0_10 Depth 2
	xorl	%r8d, %r8d
	jmp	.LBB0_10
	.p2align	4
.LBB0_13:                               #   in Loop: Header=BB0_10 Depth=2
	subq	%r9, %rdx
	jo	.LBB0_12
.LBB0_14:                               #   in Loop: Header=BB0_10 Depth=2
	incq	%r8
	cmpq	$256, %r8                       # imm = 0x100
	je	.LBB0_15
.LBB0_10:                               #   Parent Loop BB0_9 Depth=1
                                        # =>  This Inner Loop Header: Depth=2
	movq	32(%rsp,%r8,8), %r9
	testb	$1, %r9b
	jne	.LBB0_13
# %bb.11:                               #   in Loop: Header=BB0_10 Depth=2
	addq	%r9, %rdx
	jno	.LBB0_14
	jmp	.LBB0_12
	.p2align	4
.LBB0_15:                               #   in Loop: Header=BB0_9 Depth=1
	incq	%rcx
	cmpq	%rax, %rcx
	jne	.LBB0_9
.LBB0_16:
	leaq	"??_C@_05IBFPJDFI@?$CFlld?6?$AA@"(%rip), %rcx
	callq	printf
	xorl	%eax, %eax
	jmp	.LBB0_17
.LBB0_12:
	movl	$2, %ecx
	callq	__acrt_iob_func
	leaq	"??_C@_0DC@IHOLLJFL@error?$FLX?9ARITH?9OVERFLOW?$FN?3?5i64?5ari@"(%rip), %rcx
	movl	$49, %edx
	movl	$1, %r8d
	movq	%rax, %r9
	callq	fwrite
	movl	$1, %eax
.LBB0_17:
                                        # kill: def $eax killed $eax killed $rax
	movaps	2080(%rsp), %xmm6               # 16-byte Reload
	movaps	2096(%rsp), %xmm7               # 16-byte Reload
	movaps	2112(%rsp), %xmm8               # 16-byte Reload
	movaps	2128(%rsp), %xmm9               # 16-byte Reload
	movaps	2144(%rsp), %xmm10              # 16-byte Reload
	.seh_startepilogue
	addq	$2168, %rsp                     # imm = 0x878
	.seh_endepilogue
	retq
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
