// What Metal has for Swift since the release whose overlay is built: lists where Objective-C takes a pointer and a count, and ranges.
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
