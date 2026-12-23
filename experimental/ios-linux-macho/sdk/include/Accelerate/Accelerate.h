#ifndef APX_ACCELERATE_H
#define APX_ACCELERATE_H
#include <stddef.h>
#include <stdint.h>
#include <sys/types.h>
// The vDSP, vForce, vImage and BLAS calls that apps use most, in plain C.
#if defined(__cplusplus)
extern "C" {
#endif
// ---- vDSP ----
typedef unsigned long vDSP_Length;
typedef long vDSP_Stride;
typedef struct DSPComplex { float real, imag; } DSPComplex;
typedef struct DSPSplitComplex { float *realp, *imagp; } DSPSplitComplex;
typedef struct OpaqueFFTSetup *FFTSetup;
typedef int FFTDirection, FFTRadix;
enum { kFFTDirection_Forward = 1, kFFTDirection_Inverse = -1 };
enum { FFT_FORWARD = kFFTDirection_Forward, FFT_INVERSE = kFFTDirection_Inverse };
enum { kFFTRadix2 = 0, kFFTRadix3 = 1, kFFTRadix5 = 2 };
enum { FFT_RADIX2 = kFFTRadix2 };
enum { vDSP_HALF_WINDOW = 1, vDSP_HANN_DENORM = 0, vDSP_HANN_NORM = 2 };

#define APX_VV(name, a, b) \
  void name(const float *a, vDSP_Stride i##a, const float *b, vDSP_Stride i##b, float *c, vDSP_Stride ic, \
            vDSP_Length n);
APX_VV(vDSP_vadd, a, b)  // c = a + b
APX_VV(vDSP_vsub, b, a)  // c = a - b: b comes first
APX_VV(vDSP_vmul, a, b)
APX_VV(vDSP_vdiv, b, a)  // c = a / b: b comes first
APX_VV(vDSP_vmax, a, b)
APX_VV(vDSP_vmin, a, b)
#undef APX_VV
void vDSP_vsadd(const float *a, vDSP_Stride ia, const float *b, float *c, vDSP_Stride ic, vDSP_Length n);
void vDSP_vsmul(const float *a, vDSP_Stride ia, const float *b, float *c, vDSP_Stride ic, vDSP_Length n);
void vDSP_vsdiv(const float *a, vDSP_Stride ia, const float *b, float *c, vDSP_Stride ic, vDSP_Length n);
void vDSP_vsmsa(const float *a, vDSP_Stride ia, const float *b, const float *c, float *d, vDSP_Stride id,
                vDSP_Length n);
void vDSP_vabs(const float *a, vDSP_Stride ia, float *c, vDSP_Stride ic, vDSP_Length n);
void vDSP_vneg(const float *a, vDSP_Stride ia, float *c, vDSP_Stride ic, vDSP_Length n);
void vDSP_vsq(const float *a, vDSP_Stride ia, float *c, vDSP_Stride ic, vDSP_Length n);
void vDSP_vclr(float *c, vDSP_Stride ic, vDSP_Length n);
void vDSP_vfill(const float *a, float *c, vDSP_Stride ic, vDSP_Length n);
void vDSP_vramp(const float *start, const float *step, float *c, vDSP_Stride ic, vDSP_Length n);
void vDSP_vclip(const float *a, vDSP_Stride ia, const float *low, const float *high, float *d, vDSP_Stride id,
                vDSP_Length n);
void vDSP_vflt16(const short *a, vDSP_Stride ia, float *c, vDSP_Stride ic, vDSP_Length n);
void vDSP_vfix16(const float *a, vDSP_Stride ia, short *c, vDSP_Stride ic, vDSP_Length n);
void vDSP_vdbcon(const float *a, vDSP_Stride ia, const float *b, float *c, vDSP_Stride ic, vDSP_Length n,
                 unsigned int flag);
void vDSP_sve(const float *a, vDSP_Stride ia, float *c, vDSP_Length n);
void vDSP_svesq(const float *a, vDSP_Stride ia, float *c, vDSP_Length n);
void vDSP_meanv(const float *a, vDSP_Stride ia, float *c, vDSP_Length n);
void vDSP_meamgv(const float *a, vDSP_Stride ia, float *c, vDSP_Length n);
void vDSP_measqv(const float *a, vDSP_Stride ia, float *c, vDSP_Length n);
void vDSP_rmsqv(const float *a, vDSP_Stride ia, float *c, vDSP_Length n);
void vDSP_maxv(const float *a, vDSP_Stride ia, float *c, vDSP_Length n);
void vDSP_minv(const float *a, vDSP_Stride ia, float *c, vDSP_Length n);
void vDSP_maxmgv(const float *a, vDSP_Stride ia, float *c, vDSP_Length n);
void vDSP_maxvi(const float *a, vDSP_Stride ia, float *c, vDSP_Length *index, vDSP_Length n);
void vDSP_minvi(const float *a, vDSP_Stride ia, float *c, vDSP_Length *index, vDSP_Length n);
void vDSP_dotpr(const float *a, vDSP_Stride ia, const float *b, vDSP_Stride ib, float *c, vDSP_Length n);
void vDSP_hann_window(float *c, vDSP_Length n, int flag);
void vDSP_hamm_window(float *c, vDSP_Length n, int flag);
void vDSP_blkman_window(float *c, vDSP_Length n, int flag);
void vDSP_ctoz(const DSPComplex *c, vDSP_Stride ic, const DSPSplitComplex *z, vDSP_Stride iz, vDSP_Length n);
void vDSP_ztoc(const DSPSplitComplex *z, vDSP_Stride iz, DSPComplex *c, vDSP_Stride ic, vDSP_Length n);
void vDSP_zvmags(const DSPSplitComplex *a, vDSP_Stride ia, float *c, vDSP_Stride ic, vDSP_Length n);
void vDSP_zvabs(const DSPSplitComplex *a, vDSP_Stride ia, float *c, vDSP_Stride ic, vDSP_Length n);
FFTSetup vDSP_create_fftsetup(vDSP_Length log2n, FFTRadix radix);
void vDSP_destroy_fftsetup(FFTSetup setup);
// In place. The real one takes and gives the packed format: twice the transform, with the last bin in imagp[0].
void vDSP_fft_zip(FFTSetup setup, const DSPSplitComplex *c, vDSP_Stride ic, vDSP_Length log2n, FFTDirection direction);
void vDSP_fft_zrip(FFTSetup setup, const DSPSplitComplex *c, vDSP_Stride ic, vDSP_Length log2n, FFTDirection direction);

// ---- vForce ----
void vvsqrtf(float *y, const float *x, const int *n);
void vvexpf(float *y, const float *x, const int *n);
void vvlogf(float *y, const float *x, const int *n);
void vvlog10f(float *y, const float *x, const int *n);
void vvsinf(float *y, const float *x, const int *n);
void vvcosf(float *y, const float *x, const int *n);
void vvtanhf(float *y, const float *x, const int *n);
void vvfabsf(float *y, const float *x, const int *n);
void vvfloorf(float *y, const float *x, const int *n);

// ---- BLAS ----
enum CBLAS_ORDER { CblasRowMajor = 101, CblasColMajor = 102 };
enum CBLAS_TRANSPOSE { CblasNoTrans = 111, CblasTrans = 112, CblasConjTrans = 113 };
float cblas_sdot(const int n, const float *x, const int ix, const float *y, const int iy);
void cblas_sscal(const int n, const float a, float *x, const int ix);
void cblas_saxpy(const int n, const float a, const float *x, const int ix, float *y, const int iy);
float cblas_snrm2(const int n, const float *x, const int ix);
void cblas_sgemm(const enum CBLAS_ORDER order, const enum CBLAS_TRANSPOSE ta, const enum CBLAS_TRANSPOSE tb,
                 const int m, const int n, const int k, const float alpha, const float *a, const int lda,
                 const float *b, const int ldb, const float beta, float *c, const int ldc);

// ---- vImage ----
typedef unsigned long vImagePixelCount;
typedef ssize_t vImage_Error;
typedef uint32_t vImage_Flags;
typedef uint8_t Pixel_8, Pixel_8888[4];
typedef struct vImage_Buffer {
  void *data;
  vImagePixelCount height, width;
  size_t rowBytes;
} vImage_Buffer;
enum {
  kvImageNoFlags = 0,
  kvImageLeaveAlphaUnchanged = 1,
  kvImageCopyInPlace = 2,
  kvImageBackgroundColorFill = 4,
  kvImageEdgeExtend = 8,
  kvImageDoNotTile = 16,
  kvImageHighQualityResampling = 32,
  kvImageTruncateKernel = 64,
  kvImageGetTempBufferSize = 128,
};
enum {
  kvImageNoError = 0,
  kvImageRoiLargerThanInputBuffer = -21766,
  kvImageInvalidKernelSize = -21767,
  kvImageInvalidEdgeStyle = -21768,
  kvImageMemoryAllocationError = -21771,
  kvImageNullPointerArgument = -21772,
  kvImageInvalidParameter = -21773,
  kvImageBufferSizeMismatch = -21774,
};
vImage_Error vImageBoxConvolve_ARGB8888(const vImage_Buffer *src, const vImage_Buffer *dest, void *temp,
                                        vImagePixelCount x, vImagePixelCount y, uint32_t kernelHeight,
                                        uint32_t kernelWidth, const Pixel_8888 background, vImage_Flags flags);
vImage_Error vImageMatrixMultiply_ARGB8888(const vImage_Buffer *src, const vImage_Buffer *dest,
                                           const int16_t matrix[16], int32_t divisor, const int16_t *preBias,
                                           const int32_t *postBias, vImage_Flags flags);
vImage_Error vImageScale_ARGB8888(const vImage_Buffer *src, const vImage_Buffer *dest, void *temp, vImage_Flags flags);
vImage_Error vImagePermuteChannels_ARGB8888(const vImage_Buffer *src, const vImage_Buffer *dest, const uint8_t map[4],
                                            vImage_Flags flags);
vImage_Error vImagePremultiplyData_RGBA8888(const vImage_Buffer *src, const vImage_Buffer *dest, vImage_Flags flags);
vImage_Error vImageUnpremultiplyData_RGBA8888(const vImage_Buffer *src, const vImage_Buffer *dest, vImage_Flags flags);
#if defined(__cplusplus)
}
#endif
#endif
