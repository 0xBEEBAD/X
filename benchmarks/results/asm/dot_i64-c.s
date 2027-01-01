	.def	@feat.00;
	.scl	3;
	.type	0;
	.endef
	.globl	@feat.00
@feat.00 = 0
	.file	"dot_i64.c"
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
	.globl	__xmm@000000000000000000000000000d000d
	.section	.rdata,"dr",discard,__xmm@000000000000000000000000000d000d
	.p2align	4, 0x0
__xmm@000000000000000000000000000d000d:
	.short	13                              # 0xd
	.short	13                              # 0xd
	.zero	2
	.zero	2
	.zero	2
	.zero	2
	.zero	2
	.zero	2
	.globl	__xmm@00000000000000000000000000070007
	.section	.rdata,"dr",discard,__xmm@00000000000000000000000000070007
	.p2align	4, 0x0
__xmm@00000000000000000000000000070007:
	.short	7                               # 0x7
	.short	7                               # 0x7
	.zero	2
	.zero	2
	.zero	2
	.zero	2
	.zero	2
	.zero	2
	.globl	__xmm@f0f1f0f1f0f1f0f1f0f1f0f1f0f1f0f1
	.section	.rdata,"dr",discard,__xmm@f0f1f0f1f0f1f0f1f0f1f0f1f0f1f0f1
	.p2align	4, 0x0
__xmm@f0f1f0f1f0f1f0f1f0f1f0f1f0f1f0f1:
	.short	61681                           # 0xf0f1
	.short	61681                           # 0xf0f1
	.short	61681                           # 0xf0f1
	.short	61681                           # 0xf0f1
	.short	61681                           # 0xf0f1
	.short	61681                           # 0xf0f1
	.short	61681                           # 0xf0f1
	.short	61681                           # 0xf0f1
	.globl	__xmm@fff0fff0fff0fff0fff0fff0fff0fff0
	.section	.rdata,"dr",discard,__xmm@fff0fff0fff0fff0fff0fff0fff0fff0
	.p2align	4, 0x0
__xmm@fff0fff0fff0fff0fff0fff0fff0fff0:
	.short	65520                           # 0xfff0
	.short	65520                           # 0xfff0
	.short	65520                           # 0xfff0
	.short	65520                           # 0xfff0
	.short	65520                           # 0xfff0
	.short	65520                           # 0xfff0
	.short	65520                           # 0xfff0
	.short	65520                           # 0xfff0
	.globl	__xmm@000000000000000000000000001d001d
	.section	.rdata,"dr",discard,__xmm@000000000000000000000000001d001d
	.p2align	4, 0x0
__xmm@000000000000000000000000001d001d:
	.short	29                              # 0x1d
	.short	29                              # 0x1d
	.zero	2
	.zero	2
	.zero	2
	.zero	2
	.zero	2
	.zero	2
	.globl	__xmm@00000000000000000000000000030003
	.section	.rdata,"dr",discard,__xmm@00000000000000000000000000030003
	.p2align	4, 0x0
__xmm@00000000000000000000000000030003:
	.short	3                               # 0x3
	.short	3                               # 0x3
	.zero	2
	.zero	2
	.zero	2
	.zero	2
	.zero	2
	.zero	2
	.globl	__xmm@d795d795d795d795d795d795d795d795
	.section	.rdata,"dr",discard,__xmm@d795d795d795d795d795d795d795d795
	.p2align	4, 0x0
__xmm@d795d795d795d795d795d795d795d795:
	.short	55189                           # 0xd795
	.short	55189                           # 0xd795
	.short	55189                           # 0xd795
	.short	55189                           # 0xd795
	.short	55189                           # 0xd795
	.short	55189                           # 0xd795
	.short	55189                           # 0xd795
	.short	55189                           # 0xd795
	.globl	__xmm@00130013001300130013001300130013
	.section	.rdata,"dr",discard,__xmm@00130013001300130013001300130013
	.p2align	4, 0x0
__xmm@00130013001300130013001300130013:
	.short	19                              # 0x13
	.short	19                              # 0x13
	.short	19                              # 0x13
	.short	19                              # 0x13
	.short	19                              # 0x13
	.short	19                              # 0x13
	.short	19                              # 0x13
	.short	19                              # 0x13
	.globl	__xmm@00000000000000000000000000020002
	.section	.rdata,"dr",discard,__xmm@00000000000000000000000000020002
	.p2align	4, 0x0
__xmm@00000000000000000000000000020002:
	.short	2                               # 0x2
	.short	2                               # 0x2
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
	movl	$16552, %eax                    # imm = 0x40A8
	callq	__chkstk
	subq	%rax, %rsp
	.seh_stackalloc 16552
	movdqa	%xmm13, 16528(%rsp)             # 16-byte Spill
	.seh_savexmm %xmm13, 16528
	movdqa	%xmm12, 16512(%rsp)             # 16-byte Spill
	.seh_savexmm %xmm12, 16512
	movdqa	%xmm11, 16496(%rsp)             # 16-byte Spill
	.seh_savexmm %xmm11, 16496
	movdqa	%xmm10, 16480(%rsp)             # 16-byte Spill
	.seh_savexmm %xmm10, 16480
	movdqa	%xmm9, 16464(%rsp)              # 16-byte Spill
	.seh_savexmm %xmm9, 16464
	movdqa	%xmm8, 16448(%rsp)              # 16-byte Spill
	.seh_savexmm %xmm8, 16448
	movdqa	%xmm7, 16432(%rsp)              # 16-byte Spill
	.seh_savexmm %xmm7, 16432
	movdqa	%xmm6, 16416(%rsp)              # 16-byte Spill
	.seh_savexmm %xmm6, 16416
	.seh_endprologue
	movl	$2, %eax
	cmpl	$2, %ecx
	jl	.LBB0_18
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
	movdqa	__xmm@000000000000000000000000000d000d(%rip), %xmm1 # xmm1 = [13,13,u,u,u,u,u,u]
	movdqa	__xmm@00000000000000000000000000070007(%rip), %xmm2 # xmm2 = [7,7,u,u,u,u,u,u]
	movdqa	__xmm@f0f1f0f1f0f1f0f1f0f1f0f1f0f1f0f1(%rip), %xmm3 # xmm3 = [61681,61681,61681,61681,61681,61681,61681,61681]
	movdqa	__xmm@fff0fff0fff0fff0fff0fff0fff0fff0(%rip), %xmm4 # xmm4 = [65520,65520,65520,65520,65520,65520,65520,65520]
	pxor	%xmm5, %xmm5
	movdqa	__xmm@000000000000000000000000001d001d(%rip), %xmm6 # xmm6 = [29,29,u,u,u,u,u,u]
	movdqa	__xmm@00000000000000000000000000030003(%rip), %xmm7 # xmm7 = [3,3,u,u,u,u,u,u]
	movdqa	__xmm@d795d795d795d795d795d795d795d795(%rip), %xmm8 # xmm8 = [55189,55189,55189,55189,55189,55189,55189,55189]
	movdqa	__xmm@00130013001300130013001300130013(%rip), %xmm9 # xmm9 = [19,19,19,19,19,19,19,19]
	movdqa	__xmm@00000000000000000000000000020002(%rip), %xmm10 # xmm10 = [2,2,u,u,u,u,u,u]
	.p2align	4
.LBB0_6:                                # =>This Inner Loop Header: Depth=1
	movdqa	%xmm0, %xmm11
	pmullw	%xmm1, %xmm11
	paddw	%xmm2, %xmm11
	movdqa	%xmm11, %xmm12
	pmulhuw	%xmm3, %xmm12
	movdqa	%xmm12, %xmm13
	pand	%xmm4, %xmm13
	psrlw	$4, %xmm12
	paddw	%xmm13, %xmm12
	psubw	%xmm12, %xmm11
	punpcklwd	%xmm5, %xmm11           # xmm11 = xmm11[0],xmm5[0],xmm11[1],xmm5[1],xmm11[2],xmm5[2],xmm11[3],xmm5[3]
	punpckldq	%xmm5, %xmm11           # xmm11 = xmm11[0],xmm5[0],xmm11[1],xmm5[1]
	movdqa	%xmm11, 8224(%rsp,%rcx,8)
	movdqa	%xmm0, %xmm11
	pmullw	%xmm6, %xmm11
	paddw	%xmm7, %xmm11
	movdqa	%xmm11, %xmm12
	pmulhuw	%xmm8, %xmm12
	psrlw	$4, %xmm12
	pmullw	%xmm9, %xmm12
	psubw	%xmm12, %xmm11
	punpcklwd	%xmm5, %xmm11           # xmm11 = xmm11[0],xmm5[0],xmm11[1],xmm5[1],xmm11[2],xmm5[2],xmm11[3],xmm5[3]
	punpckldq	%xmm5, %xmm11           # xmm11 = xmm11[0],xmm5[0],xmm11[1],xmm5[1]
	movdqa	%xmm11, 32(%rsp,%rcx,8)
	addq	$2, %rcx
	paddw	%xmm10, %xmm0
	cmpq	$1024, %rcx                     # imm = 0x400
	jne	.LBB0_6
# %bb.7:
	xorl	%edx, %edx
	testq	%rax, %rax
	jle	.LBB0_17
# %bb.8:
	xorl	%ecx, %ecx
.LBB0_9:                                # =>This Loop Header: Depth=1
                                        #     Child Loop BB0_10 Depth 2
	xorl	%r8d, %r8d
	.p2align	4
.LBB0_10:                               #   Parent Loop BB0_9 Depth=1
                                        # =>  This Inner Loop Header: Depth=2
	movq	8224(%rsp,%r8,8), %r9
	imulq	32(%rsp,%r8,8), %r9
	jo	.LBB0_11
# %bb.12:                               #   in Loop: Header=BB0_10 Depth=2
	addq	%r9, %rdx
	jo	.LBB0_11
# %bb.13:                               #   in Loop: Header=BB0_10 Depth=2
	movq	8232(%rsp,%r8,8), %r9
	imulq	40(%rsp,%r8,8), %r9
	jo	.LBB0_11
# %bb.14:                               #   in Loop: Header=BB0_10 Depth=2
	addq	%r9, %rdx
	jo	.LBB0_11
# %bb.15:                               #   in Loop: Header=BB0_10 Depth=2
	addq	$2, %r8
	cmpq	$1024, %r8                      # imm = 0x400
	jne	.LBB0_10
# %bb.16:                               #   in Loop: Header=BB0_9 Depth=1
	incq	%rcx
	cmpq	%rax, %rcx
	jne	.LBB0_9
.LBB0_17:
	leaq	"??_C@_05IBFPJDFI@?$CFlld?6?$AA@"(%rip), %rcx
	callq	printf
	xorl	%eax, %eax
	jmp	.LBB0_18
.LBB0_11:
	movl	$2, %ecx
	callq	__acrt_iob_func
	leaq	"??_C@_0DC@IHOLLJFL@error?$FLX?9ARITH?9OVERFLOW?$FN?3?5i64?5ari@"(%rip), %rcx
	movl	$49, %edx
	movl	$1, %r8d
	movq	%rax, %r9
	callq	fwrite
	movl	$1, %eax
.LBB0_18:
                                        # kill: def $eax killed $eax killed $rax
	movaps	16416(%rsp), %xmm6              # 16-byte Reload
	movaps	16432(%rsp), %xmm7              # 16-byte Reload
	movaps	16448(%rsp), %xmm8              # 16-byte Reload
	movaps	16464(%rsp), %xmm9              # 16-byte Reload
	movaps	16480(%rsp), %xmm10             # 16-byte Reload
	movaps	16496(%rsp), %xmm11             # 16-byte Reload
	movaps	16512(%rsp), %xmm12             # 16-byte Reload
	movaps	16528(%rsp), %xmm13             # 16-byte Reload
	.seh_startepilogue
	addq	$16552, %rsp                    # imm = 0x40A8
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
