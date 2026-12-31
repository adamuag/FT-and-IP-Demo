"""Theory text for the Documentation page and short method notes shown in the app."""

NOTES = {
    "filter": {
        "Low-pass": "Keeps frequencies near the centre of the spectrum: smooth shading stays, edges and noise are reduced.",
        "High-pass": "Removes frequencies near the centre, including the mean: edges and texture stay, smooth areas go to zero.",
        "Band-pass": "Keeps a ring of frequencies around the cutoff radius, isolating detail of one particular scale.",
    },
    "profile": {
        "Ideal": "Gain is exactly 0 or 1. The sharp cutoff is selective but causes ringing (Gibbs phenomenon).",
        "Gaussian": "Gain changes smoothly, so there is no ringing, but the separation between frequencies is less sharp.",
    },
    "kernel": {
        "Moving average": "Equal weights. Its frequency response is sinc-like, with zeros and negative side lobes.",
        "Gaussian": "Bell-shaped weights (σ = width / 6). Its response falls smoothly, with very small side lobes.",
    },
    "noise": {
        "Gaussian": "Additive, zero-mean noise that is independent of the signal, such as electronic sensor noise.",
        "Salt & pepper": "Randomly chosen pixels become black or white, such as dead pixels or transmission errors.",
        "Speckle": "Multiplicative noise whose size grows with intensity, as seen in ultrasound, radar and laser images.",
        "None": "No noise is added, which shows what the denoising filter does to clean detail.",
    },
    "denoise": {
        "Gaussian": "Distance-weighted average controlled by sigma (filter size is not used). Good for Gaussian noise; blurs edges.",
        "Median": "Middle value of each window (sigma is not used). Removes isolated impulses while keeping step edges.",
        "Mean": "Unweighted window average (sigma is not used). Reduces random noise but blurs edges strongly.",
    },
    "blur": {
        "Gaussian": "Smooth, isotropic low-pass filter. Strength is set by sigma; filter size is not used.",
        "Mean": "Box filter over the chosen window; sigma is not used. Can leave blocky or streaked artefacts.",
        "Median": "Non-linear window median; sigma is not used. Removes small bright or dark details, keeps large edges.",
    },
    "edge": {
        "Sobel": "First derivative: gradient magnitude. Sizes above 3 smooth the resulting edge map.",
        "Laplacian": "Second derivative: edges are sign changes, so flat areas appear mid-grey. Sizes above 3 smooth the result.",
        "Canny": "Multi-stage detector giving thin, connected binary edges (sigma = 1). Filter size is not used.",
    },
    "transform": {
        "Rotate": "Turns the image about its centre with bilinear interpolation. Corners leaving the frame are lost.",
        "Scale": "Zooms about the centre with bilinear interpolation, then crops or pads to the original size.",
        "Mirror horizontally": "Reverses the order of the columns (left becomes right). No interpolation is needed.",
        "Mirror vertically": "Reverses the order of the rows (top becomes bottom). No interpolation is needed.",
        "Translate": "Moves the image right and down by positive offsets. Uncovered pixels are filled with zero.",
    },
    "segmentation": {
        "Threshold": "Splits pixels by intensity alone: values at or above the cutoff are foreground.",
        "Contours": "Draws the boundaries between foreground and background of the thresholded mask.",
        "Hough transform": "Finds parametric shapes: edge pixels vote for the lines or circles that pass through them.",
    },
    "hough": {
        "Lines": "Each edge pixel votes for every (angle, distance) pair of a line through it.",
        "Circles": "Each edge pixel votes for possible centres at each radius. Large images are reduced to 256 pixels first.",
    },
}

DOCUMENTS = [
    ("Image loading and dimensionality", r"""
**Theory.** A digital image is a function $f(x,y)$ sampled on a grid and quantized to a finite set of levels. Colour
images add a channel axis, volumes a depth axis $Z$, and time series a frame axis $T$. The methods here work on one
2D plane at a time.

**Luminance.** The eye is most sensitive to green and least to blue, so colour is converted with unequal weights:
$$
Y = 0.2125R + 0.7154G + 0.0721B
$$

**Normalization.** Mapping the range to $[0,1]$ makes parameters comparable across data types:
$$
I_n=\frac{I-I_{min}}{I_{max}-I_{min}}
$$
A constant image maps to zero. Because the mapping uses each image's own range, absolute intensities are not kept.

**Steps:** load with Pillow (honouring EXIF orientation) or NumPy with `allow_pickle=False`; accept only non-empty,
finite, real 2D to 4D arrays; select the frame and slice; convert colour to luminance; normalize.
"""),
    ("Fourier transform and frequency filtering", r"""
**Theory.** The 2D discrete Fourier transform (DFT) writes an image as a sum of complex sinusoids, each with a
direction and spatial frequency:
$$
F(u,v)=\sum_{x=0}^{M-1}\sum_{y=0}^{N-1} f(x,y)\,e^{-j2\pi(ux/M+vy/N)}
$$
$$
f(x,y)=\frac{1}{MN}\sum_{u=0}^{M-1}\sum_{v=0}^{N-1} F(u,v)\,e^{j2\pi(ux/M+vy/N)}
$$

**Properties.**
- $F(0,0)$ is the sum of all pixels (mean brightness times $MN$).
- $|F|$ says how strong each pattern is; the phase $\angle F$ says where it lies and carries most of the structure.
- A real image has a conjugate-symmetric spectrum, $F(-u,-v)=F^*(u,v)$.
- The DFT treats the image as periodic, so mismatched opposite borders create a bright cross in the spectrum.
- The fast Fourier transform (FFT) computes it in $O(MN\log MN)$ rather than $O(M^2N^2)$ operations.

**Filtering.** After `fftshift` moves zero frequency to the centre, a mask $H$ is applied: $G=H\cdot F$. With
$D(u,v)$ the distance from the centre and $D_0$ the cutoff:
$$
H_{ideal}=\begin{cases}1,&D\leq D_0\\0,&D>D_0\end{cases}\qquad
H_{Gauss}=e^{-D^2/(2D_0^2)}\qquad H_{high}=1-H_{low}
$$
The ideal band-pass keeps $D_0-W/2\leq D\leq D_0+W/2$. The Gaussian band-pass is the difference of two Gaussian
low-passes with those radii, so its peak gain is below 1.

**Ringing.** An ideal disc corresponds in space to an oscillating, sinc-like kernel, which produces ripples beside
edges. A Gaussian transforms into another Gaussian and does not ripple. The display is $20\ln(1+|F|)$ to compress
the very large dynamic range.

```python
spectrum = fftshift(fft2(image))
filtered = real(ifft2(ifftshift(spectrum * mask)))
```
"""),
    ("Animated Fourier wave decomposition", r"""
**Theory.** Fourier analysis states that a periodic signal can be built from sinusoids at whole-number multiples of
a base frequency. Here:
$$
s(t)=\sum_{k=1}^{K} A_k\sin(2\pi f_k t+\phi_k)
$$
Sinusoids with different integer frequencies are **orthogonal** over one period, so the transform can measure each
one independently of the others.

**Amplitude spectrum.** A real sinusoid of amplitude $A$ splits into two complex terms at $\pm f$, each of size
$AN/2$ in an $N$-point DFT. The one-sided amplitude is therefore $2|S[f]|/N$, except at zero and Nyquist
frequencies, which are not doubled.

**Phase** moves a wave in time and changes how waves add, but leaves the amplitude spectrum of separate frequencies
unchanged. Waves with the same frequency can reinforce or cancel.

```python
combined = sum(A[k] * sin(2*pi*f[k]*t + phase[k]) for k in range(K))
amplitude = 2 * abs(rfft(combined)) / len(t)
```
"""),
    ("1D convolution and Nyquist filtering", r"""
**Convolution** describes any linear, shift-invariant system: the output is the input weighted by the system's
impulse response $h$. Here it is periodic:
$$
y[n]=\sum_k h[k]\,s[(n-k) \bmod N] \quad\Longleftrightarrow\quad Y[f]=H[f]\,S[f]
$$
Sinusoids pass through such a system at the same frequency, scaled by $|H[f]|$. A wider kernel has a narrower
frequency response and therefore smooths more.

**Sampling theorem (Nyquist–Shannon).** A band-limited signal can be recovered exactly from $f_s$ samples per
interval if every frequency satisfies $f < f_s/2$. Sampling makes the spectrum repeat every $f_s$, so a higher
frequency is indistinguishable from
$$
f_{alias}=\left|f-f_s\,\mathrm{round}(f/f_s)\right|
$$
At exactly $f_s/2$ the sampled amplitude depends on the phase and can be zero.

**Anti-aliasing filter.** An ideal low-pass removes $f\geq f_s/2$ *before* sampling. Once aliased, false and true
frequencies cannot be separated. Real filters have a gradual transition, so systems sample somewhat above twice the
highest frequency of interest.

```python
output = convolve1d(signal, kernel, mode="wrap")
waves = [w for w in waves if w.frequency < sampling_rate / 2]
reconstructed = resample(samples, dense_length)   # periodic sinc interpolation
```
"""),
    ("Gamma correction", r"""
**Theory.** Cameras, displays and human vision do not respond linearly to light. A power law models this and is
used to redistribute tonal levels:
$$
I_{out}=I_{in}^{\gamma}, \qquad I_{in},I_{out}\in[0,1]
$$
The slope of the curve is the local contrast gain, $\gamma I^{\gamma-1}$. With $\gamma<1$ dark tones are spread out
and bright tones compressed (the image brightens). With $\gamma>1$ the reverse happens (it darkens). Black and white
stay fixed, and because the curve is monotonic the order of intensities is preserved.

**Limitations.** One curve applies to every pixel, so it cannot adapt to local lighting, and it can amplify noise
where the slope is high.
"""),
    ("Thresholding and Otsu segmentation", r"""
**Theory.** Thresholding classifies pixels by intensity. It works well when object and background form two separated
peaks in the histogram:
$$
M(x,y)=\begin{cases}1,&I(x,y)>T\\0,&\text{otherwise}\end{cases}
$$
The Thresholding tab uses $I>T$; the Segmentation tab uses $I\geq T$.

**Otsu's method** chooses $T$ from the histogram. With class probabilities $\omega_0,\omega_1$, means
$\mu_0,\mu_1$ and variances $\sigma_0^2,\sigma_1^2$, it minimizes the within-class variance
$$
\sigma_w^2(t)=\omega_0(t)\sigma_0^2(t)+\omega_1(t)\sigma_1^2(t)
$$
Total variance is fixed and equals within-class plus between-class variance, so this is the same as maximizing
$$
\sigma_b^2(t)=\omega_0(t)\,\omega_1(t)\,[\mu_0(t)-\mu_1(t)]^2
$$

**Limitations.** Uneven illumination, heavy noise, strongly unequal class sizes or a single-peak histogram give poor
results. It also ignores pixel position.
"""),
    ("Spatial convolution and frequency-domain equivalent", r"""
**Theory.** Linear filtering replaces each pixel by a weighted sum of its neighbourhood:
$$
(g*K)(x,y)=\sum_{i=-a}^{a}\sum_{j=-a}^{a}K(i,j)\,g(x-i,y-j)
$$
The **convolution theorem** states that $\mathcal F\{g*K\}=\mathcal F\{g\}\cdot\mathcal F\{K\}$. For the DFT this
holds for *periodic* (circular) convolution, so the app wraps the borders in both implementations. The remaining
difference is floating-point rounding.

**Kernels.** The $n\times n$ smoothing kernel has weights $1/n^2$. Sharpening uses $2\delta-K_{mean}$:
$$
g_{sharp}=2g-g*K_{mean}=g+(g-g*K_{mean})
$$
This is *unsharp masking*: the detail removed by blurring is added back. Both kernels sum to 1, so mean brightness
is preserved. Sharpened values may fall outside $[0,1]$.

**Cost.** Direct convolution needs about $MNn^2$ operations; the FFT route is nearly independent of $n$, so it wins
for large kernels.

```python
spatial = convolve(image, kernel, mode="wrap")
frequency = real(ifft2(fft2(image) * fft2(kernel_wrapped_to_origin)))
```
"""),
    ("Denoising and blur filters", r"""
**Theory.** Smoothing assumes that neighbouring pixels share a similar true value while noise varies independently.
Averaging $n$ independent noise samples divides their variance by $n$, at the price of blurring real detail.

**Gaussian:**
$$
G(x,y)=\frac{1}{2\pi\sigma^2}\,e^{-(x^2+y^2)/(2\sigma^2)}
$$
It is rotationally symmetric, separable into two 1D passes, and has a Gaussian frequency response, so it does not
ring. Larger $\sigma$ means stronger smoothing.

**Mean:** equal weights $1/n^2$. Simple and fast, but its sinc-like response lets some high frequencies through with
reversed sign.

**Median:** the middle value of the sorted window. It is non-linear, has no frequency response, ignores outliers
that fill less than half the window, and preserves straight step edges. It can erase thin lines and corners.

Borders are reflected. The denoised result is contrast-stretched for display.
"""),
    ("Added noise models", r"""
**Gaussian (additive):** $I_n=I+\eta,\quad \eta\sim\mathcal N(0,\sigma^2)$. A common model for thermal and read-out
noise, and by the central limit theorem for many small combined disturbances.

**Speckle (multiplicative):** $I_n=I(1+\eta)$. The standard deviation is $\sigma I$, so bright areas are noisier
and black stays black. It arises from interference in coherent imaging.

**Salt-and-pepper (impulse):** each pixel becomes 0 with probability $p/2$, 1 with probability $p/2$, and is
otherwise unchanged.

Results are clipped to $[0,1]$, which slightly biases noise near black and white. The seed passed to
`default_rng(seed)` makes each pattern reproducible.
"""),
    ("Edge detection", r"""
**Theory.** Edges are rapid intensity changes: peaks of the first derivative, or zero crossings of the second.
Differentiation amplifies noise, so smoothing is usually combined with it.

**Sobel** uses a central difference in one direction and $[1,2,1]$ smoothing in the other:
$$
S_x=\begin{bmatrix}-1&0&1\\-2&0&2\\-1&0&1\end{bmatrix},\quad S_y=S_x^{T},\quad
|\nabla I|=\sqrt{G_x^2+G_y^2},\quad \theta=\operatorname{atan2}(G_y,G_x)
$$

**Laplacian:**
$$
\nabla^2 I=I_{xx}+I_{yy}\approx\begin{bmatrix}0&1&0\\1&-4&1\\0&1&0\end{bmatrix}*I
$$
It responds equally in all directions, is very sensitive to noise, and gives double edges.

**Canny:**
1. Gaussian smoothing.
2. Gradient magnitude and direction.
3. Non-maximum suppression along the gradient, which thins edges.
4. Hysteresis: strong pixels start edges, and weaker pixels are kept only if connected to them.

For Sobel and Laplacian, sizes above 3 apply extra Gaussian smoothing to the result. Output is normalized for display.
"""),
    ("Geometric transforms", r"""
**Theory.** A geometric transform moves pixels rather than changing their values. To avoid holes, each output pixel
is mapped *backwards* to a source position, and the value there is interpolated. These are affine transforms, which
keep straight lines straight and parallel lines parallel.

**Rotation** about the centre $c$:
$$
p'=R(\theta)(p-c)+c,\qquad
R(\theta)=\begin{bmatrix}\cos\theta&-\sin\theta\\\sin\theta&\cos\theta\end{bmatrix}
$$

**Scaling:** $I_s(p)=I\big((p-c)/s+c\big)$. **Translation:** $I_t(x,y)=I(x-t_x,y-t_y)$.
**Mirroring** reverses the column or row order.

**Interpolation.** Bilinear interpolation weights the four nearest pixels. It is smooth and fast but slightly blurs.
Shrinking without first low-pass filtering can alias. Areas with no source pixel are filled with zero.
"""),
    ("Simple threshold contour segmentation", r"""
**Theory.** Segmentation divides an image into meaningful regions. Thresholding gives a binary mask
$M = [I\geq T]$, from which both boundaries and regions are derived.

**Contours** are iso-lines of the mask at level 0.5, found with *marching squares*: each $2\times2$ block of pixels is
classified by which corners are above the level, and line pieces are placed by interpolation and joined.

**Connected components.** Foreground pixels are grouped when they share an edge (4-connectivity); pixels touching
only diagonally belong to different regions. Each region is shown on its own image with the rest dimmed, ordered by
area. A minimum area hides small specks, which are often noise.

```python
mask = image >= threshold
contours = find_contours(mask, level=0.5)
labels = label(mask, connectivity=1)
```
"""),
    ("Hough line transform", r"""
**Theory.** The Hough transform turns global shape detection into peak finding. A line in normal form is
$$
\rho=x\cos\theta+y\sin\theta
$$
which, unlike slope and intercept, handles vertical lines. One image point traces a sinusoid in $(\rho,\theta)$
space; points on the same line have sinusoids that cross at that line's parameters.

**Algorithm.** Detect Canny edges, let each edge pixel add a vote for each of 720 angles, then pick well-separated
peaks in the accumulator. Peaks below half of the strongest are ignored.

**Properties.** It tolerates gaps and noise. It reports infinite lines, not segment end points, and dense texture can
produce false peaks.
"""),
    ("Hough circle transform", r"""
**Theory.** A circle has three parameters, centre $(a,b)$ and radius $r$:
$$
(x-a)^2+(y-b)^2=r^2
$$
For each candidate radius, every edge pixel votes along a circle of that radius around itself. These circles
intersect at the true centre. Votes are divided by circumference so that large circles are not favoured.

**Cost** grows with the number of edge pixels, radii and image size. The app therefore reduces images larger than 256
pixels and scales the results back, which limits precision. A narrow radius range is faster and gives fewer false
positives.
"""),
]
