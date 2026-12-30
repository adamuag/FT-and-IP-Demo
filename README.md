# Image Processing Lab

A Streamlit application for experimenting with Fourier filtering, animated wave decomposition, intensity transformations, and equivalent spatial and frequency-domain filters.

## Run

Install the packages listed in `requirements.txt` in a Python environment, then run `streamlit run app.py` from this directory. The built-in scikit-image camera sample is available immediately.

The sidebar accepts PNG, JPEG, and numeric, finite, real-valued NPY arrays. Supported shapes are `(Y, X)`, `(Y, X, 3/4)`, `(Z, Y, X)`, and `(T, Z, Y, X)`. For ambiguous 3D arrays whose last dimension is 3 or 4, choose the intended layout in the sidebar. NPY files are loaded without pickle support. RGBA alpha is used for preview compositing; processing uses RGB luminance.

Processing uses the active slice, normalized to `[0, 1]`; constant-valued inputs become zero. RGB images are converted to luminance for all frequency and intensity operations, regardless of the preview toggle. Frequency radii and widths are measured in discrete FFT bins. Spatial and frequency comparisons use the same 3 by 3 kernel and periodic boundary conditions.

Run the numerical checks with `python -m unittest test_image_processing`.