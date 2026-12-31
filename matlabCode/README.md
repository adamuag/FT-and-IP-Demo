# MATLAB Image Processing Desktop App

`ImageProcessingApp.m` creates a programmatic MATLAB desktop UI equivalent to the Streamlit application. It uses `uifigure`, `uilistbox`, tabs, sliders, drop-downs, and MATLAB axes; no binary `.mlapp` file is required.

## Run

```matlab
cd('h:\bak\FT and IP Demo\matlabCode')
runApp
```

Or open `runApp.m` in MATLAB and press Run. The app starts with a built-in synthetic or MATLAB camera sample and remains usable without an uploaded image.

## Supported views

- Fourier filtering: FFT spectrum, ideal/Gaussian masks, low-pass, high-pass, band-pass, and inverse FFT.
- Fourier intuition: three adjustable sinusoidal waves with FFT amplitudes and an animated frequency sweep, an animated convolution (moving average or Gaussian kernel), and Nyquist sampling, aliasing and anti-aliasing filtering.
- Intensity and filtering: tabs for gamma, manual/Otsu thresholding, spatial versus frequency convolution, image operations (denoising, blur, edge detection, geometric transforms), and segmentation (threshold, contours, Hough lines and circles, with each region shown as a separate image).

The Streamlit documentation page and its links are not part of the MATLAB app.

Results match the Python app except that Canny edges (and therefore Hough detections) and the Otsu cutoff differ slightly, and the same noise seed gives a different noise pattern.

## Supported uploads

PNG, JPEG, TIFF, BMP, MAT, and numeric or boolean NPY files are accepted. MAT files load the first variable. NPY files are read by `readNPY.m`. 3D arrays with 3 or 4 channels in the last dimension are treated as colour `(Y,X,C)` by default; other 3D arrays and 4D arrays expose slice/frame controls.

## Requirements

- MATLAB R2026a or a compatible recent release.
- Image Processing Toolbox.

## Test

```matlab
cd('h:\bak\FT and IP Demo\matlabCode')
run('testImageProcessing.m')
results = runtests('ImageProcessingFunctionsTest')  % numerics and file loading
results = runtests('ImageProcessingAppTest')        % UI; skipped without a display
```

