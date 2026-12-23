// ARM64 Linux Objective-C message dispatch trampolines matching Apple's iOS ARM64 ABI.
// Preserves x0-x8, d0-d7, and caller's stack pointer (for Darwin stack-passed varargs).
.text
.align 4

.global apksim_objc_msgSend
.type apksim_objc_msgSend, %function
apksim_objc_msgSend:
    // If self (x0) == nil, return 0 in x0 and d0 immediately (standard ObjC nil-messaging).
    cbz x0, .Lnil_ret

    // Capture caller's SP (pointing to Darwin stack-passed varargs) before pushing frame.
    mov x9, sp
    adrp x10, apksim_darwin_va_sp
    str x9, [x10, :lo12:apksim_darwin_va_sp]

    // Save argument registers x0-x8, d0-d7, and fp/lr (16-byte aligned frame = 160 bytes).
    stp x29, x30, [sp, #-160]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    stp x2, x3, [sp, #32]
    stp x4, x5, [sp, #48]
    stp x6, x7, [sp, #64]
    str x8, [sp, #80]
    stp d0, d1, [sp, #96]
    stp d2, d3, [sp, #112]
    stp d4, d5, [sp, #128]
    stp d6, d7, [sp, #144]

    // Lookup IMP: void *apksim_objc_lookup_imp(void *self, const char *sel)
    bl apksim_objc_lookup_imp
    mov x16, x0

    // Restore all argument registers and caller frame.
    ldp d6, d7, [sp, #144]
    ldp d4, d5, [sp, #128]
    ldp d2, d3, [sp, #112]
    ldp d0, d1, [sp, #96]
    ldr x8, [sp, #80]
    ldp x6, x7, [sp, #64]
    ldp x4, x5, [sp, #48]
    ldp x2, x3, [sp, #32]
    ldp x0, x1, [sp, #16]
    ldp x29, x30, [sp], #160

    cbz x16, .Lnil_ret
    br x16

.Lnil_ret:
    mov x0, #0
    mov x1, #0
    fmov d0, xzr
    fmov d1, xzr
    fmov d2, xzr
    fmov d3, xzr
    ret

.align 4
.global apksim_objc_msgSendSuper2
.type apksim_objc_msgSendSuper2, %function
apksim_objc_msgSendSuper2:
    cbz x0, .Lnil_ret
    // struct objc_super { void *receiver; void *current_class; }
    mov x9, sp
    adrp x10, apksim_darwin_va_sp
    str x9, [x10, :lo12:apksim_darwin_va_sp]

    stp x29, x30, [sp, #-160]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    stp x2, x3, [sp, #32]
    stp x4, x5, [sp, #48]
    stp x6, x7, [sp, #64]
    str x8, [sp, #80]
    stp d0, d1, [sp, #96]
    stp d2, d3, [sp, #112]
    stp d4, d5, [sp, #128]
    stp d6, d7, [sp, #144]

    // Lookup superclass IMP: void *apksim_objc_lookup_super2(void *super_ptr, const char *sel)
    bl apksim_objc_lookup_super2
    mov x16, x0

    ldp d6, d7, [sp, #144]
    ldp d4, d5, [sp, #128]
    ldp d2, d3, [sp, #112]
    ldp d0, d1, [sp, #96]
    ldr x8, [sp, #80]
    ldp x6, x7, [sp, #64]
    ldp x4, x5, [sp, #48]
    ldp x2, x3, [sp, #32]
    ldp x0, x1, [sp, #16]
    ldp x29, x30, [sp], #160

    // Replace x0 (objc_super*) with receiver ([x0, #0]) before tail-calling superclass IMP.
    ldr x0, [x0, #0]
    cbz x16, .Lnil_ret
    br x16

// Preserves every register (used for _objc_release, _objc_release_xN, _objc_retain, _objc_claimAutoreleasedReturnValue).
.align 4
.global apksim_objc_noop_ret
.type apksim_objc_noop_ret, %function
apksim_objc_noop_ret:
    ret
