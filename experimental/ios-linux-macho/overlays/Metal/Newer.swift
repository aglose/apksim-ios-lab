// What Metal has for Swift since the release whose overlay is built: lists where Objective-C takes a pointer and a count, and ranges.
import Foundation
import Metal

extension MTLRenderCommandEncoder {
    public func useResources(_ resources: [any MTLResource], usage: MTLResourceUsage, stages: MTLRenderStages) {
        __use(resources, count: resources.count, usage: usage, stages: stages)
    }

    public func useHeaps(_ heaps: [any MTLHeap], stages: MTLRenderStages) { __use(heaps, count: heaps.count, stages: stages) }
}

extension MTLTexture {
    public func makeTextureView(pixelFormat: MTLPixelFormat, textureType: MTLTextureType, levels levelRange: Range<Int>, slices sliceRange: Range<Int>,
                                swizzle: MTLTextureSwizzleChannels) -> (any MTLTexture)? {
        __newTextureView(with: pixelFormat, textureType: textureType, levels: NSRange(levelRange), slices: NSRange(sliceRange), swizzle: swizzle)
    }
}

extension MTLArgumentEncoder {
    public func setRenderPipelineStates(_ pipelines: [(any MTLRenderPipelineState)?], range: Range<Int>) {
        __setRenderPipelineStates(pipelines, with: NSRange(range))
    }

    public func setComputePipelineStates(_ pipelines: [(any MTLComputePipelineState)?], range: Range<Int>) {
        __setComputePipelineStates(pipelines, with: NSRange(range))
    }
}

// Indirect command buffers, residency sets and Metal 4: ranges and lists.
extension MTLIndirectCommandBuffer {
    public func reset(_ range: Range<Int>) { __reset(with: NSRange(range)) }
}

extension MTLResidencySet {
    public func addAllocations(_ allocations: [any MTLAllocation]) { __addAllocations(allocations, count: allocations.count) }
    public func removeAllocations(_ allocations: [any MTLAllocation]) { __removeAllocations(allocations, count: allocations.count) }
}

extension MTLCommandQueue {
    public func addResidencySets(_ residencySets: [any MTLResidencySet]) { __addResidencySets(residencySets, count: residencySets.count) }
    public func removeResidencySets(_ residencySets: [any MTLResidencySet]) { __removeResidencySets(residencySets, count: residencySets.count) }
}

extension MTLCommandBuffer {
    public func useResidencySets(_ residencySets: [any MTLResidencySet]) { __useResidencySets(residencySets, count: residencySets.count) }
}

@available(iOS 26.0, *)
extension MTL4CommandQueue {
    public func commit(_ commandBuffers: [any MTL4CommandBuffer], options: MTL4CommitOptions? = nil) { __commit(commandBuffers, count: commandBuffers.count, options: options) }
    public func addResidencySets(_ residencySets: [any MTLResidencySet]) { __addResidencySets(residencySets, count: residencySets.count) }
    public func removeResidencySets(_ residencySets: [any MTLResidencySet]) { __removeResidencySets(residencySets, count: residencySets.count) }
}

@available(iOS 26.0, *)
extension MTL4CommandBuffer {
    public func makeRenderCommandEncoder(descriptor: MTL4RenderPassDescriptor) -> (any MTL4RenderCommandEncoder)? { __renderCommandEncoder(with: descriptor) }
    public func useResidencySets(_ residencySets: [any MTLResidencySet]) { __useResidencySets(residencySets, count: residencySets.count) }
}

@available(iOS 26.0, *)
extension MTL4CommandEncoder {
    public func barrier(afterQueueStages: MTLStages, beforeStages: MTLStages, visibilityOptions: MTL4VisibilityOptions = .device) {
        __barrier(afterQueueStages: afterQueueStages, beforeStages: beforeStages, visibilityOptions: visibilityOptions)
    }

    public func barrier(afterEncoderStages: MTLStages, beforeEncoderStages: MTLStages, visibilityOptions: MTL4VisibilityOptions = .device) {
        __barrier(afterEncoderStages: afterEncoderStages, beforeEncoderStages: beforeEncoderStages, visibilityOptions: visibilityOptions)
    }
}

@available(iOS 26.0, *)
extension MTL4CounterHeap {
    public func resolveCounterRange(_ range: Range<Int>) throws -> Data? { __resolveCounterRange(NSRange(range)) }
    public func invalidateCounterRange(_ range: Range<Int>) { __invalidateCounterRange(NSRange(range)) }
}

@available(iOS 26.0, *)
extension MTL4Compiler {
    public func makeComputePipelineState(descriptor: MTL4ComputePipelineDescriptor, compilerTaskOptions: MTL4CompilerTaskOptions? = nil) throws -> any MTLComputePipelineState {
        try __newComputePipelineState(with: descriptor, compilerTaskOptions: compilerTaskOptions)
    }

    public func makeRenderPipelineState(descriptor: MTL4PipelineDescriptor, compilerTaskOptions: MTL4CompilerTaskOptions? = nil) throws -> any MTLRenderPipelineState {
        try __newRenderPipelineState(with: descriptor, compilerTaskOptions: compilerTaskOptions)
    }
}
