# MATLAB Image Processing Desktop App

`ImageProcessingApp.m` creates a programmatic MATLAB desktop UI equivalent to the Streamlit application. It uses `uifigure`, `uilistbox`, tabs, sliders, drop-downs, and MATLAB axes; no binary `.mlapp` file is required.

## Run

```matlab
cd('h:\bak\sample_app\matlabCode')
runApp
```

Or open `runApp.m` in MATLAB and press Run. The app starts with a built-in synthetic or MATLAB camera sample and remains usable without an uploaded image.

## Supported views

- Fourier filtering: FFT spectrum, ideal/Gaussian masks, low-pass, high-pass, band-pass, and inverse FFT.
- Fourier intuition: three adjustable sinusoidal waves, FFT amplitudes, and animated frequency sweep.
- Intensity and filtering: gamma, manual/Otsu thresholding, spatial versus frequency convolution, denoising, blur, edge detection, and geometric transforms.
- Segmentation: threshold mask, contours, Hough lines, and Hough circles.
- Documentation: formulas, algorithm steps, and pseudocode.

## Supported uploads

PNG, JPEG, TIFF, BMP, MAT, and numeric NPY files are accepted. MAT files load the first workspace variable. NPY support is intended for numeric 2D-4D arrays and uses `readNPY.m`. 3D color arrays are interpreted as `(Y,X,C)` by default; non-color 3D arrays and 4D arrays expose slice/frame controls.

## Requirements

- MATLAB R2026a or a compatible recent release.
- Image Processing Toolbox is required for `imgaussfilt`, `imfilter`, `edge`, `graythresh`, `bwboundaries`, `hough`, `houghpeaks`, `imfindcircles`, and related functions.

## Test

```matlab
cd('h:\bak\sample_app\matlabCode')
run('testImageProcessing.m')
results = runtests('ImageProcessingFunctionsTest')  % full unit test suite
```
