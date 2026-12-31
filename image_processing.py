"""Numerical helpers for the image-processing demonstrations."""

import io

import numpy as np
from PIL import Image, ImageOps
from scipy import ndimage, signal
from skimage import color, feature, filters, measure, transform


def load_image(contents, filename):
    if filename.lower().endswith(".npy"):
        image = np.load(io.BytesIO(contents), allow_pickle=False)
    else:
        with Image.open(io.BytesIO(contents)) as source:
            image = np.asarray(ImageOps.exif_transpose(source).convert(
                "RGBA" if "A" in source.getbands() else "RGB"
            )) if source.mode not in ("1", "L", "I", "F", "I;16") else np.asarray(ImageOps.exif_transpose(source))
    if image.ndim not in (2, 3, 4) or any(size == 0 for size in image.shape):
        raise ValueError("Expected a non-empty 2D, 3D, or 4D image array.")
    if not (np.issubdtype(image.dtype, np.number) or image.dtype == np.bool_):
        raise ValueError("Image data must be numeric or boolean.")
    if np.iscomplexobj(image) or not np.isfinite(image).all():
        raise ValueError("Image data must contain only finite, real values.")
    return image


def is_color(image):
    return image.ndim == 3 and image.shape[-1] in (3, 4)


def normalize(image):
    values = np.asarray(image, dtype=np.float64)
    minimum, maximum = float(values.min()), float(values.max())
    if maximum == minimum:
        return np.zeros_like(values)
    return (values - minimum) / (maximum - minimum)


def grayscale(image):
    if not is_color(image):
        return np.asarray(image, dtype=np.float64)
    rgb = normalize(image[..., :3])
    return color.rgb2gray(rgb)


def frequency_mask(shape, kind, profile, cutoff, width):
    rows, columns = shape
    y = np.arange(rows) - rows // 2
    x = np.arange(columns) - columns // 2
    distance = np.hypot(y[:, None], x[None, :])
    cutoff = max(float(cutoff), np.finfo(float).eps)
    width = max(float(width), np.finfo(float).eps)
    if kind == "Band-pass":
        inner = max(0.0, cutoff - width / 2.0)
        outer = cutoff + width / 2.0
        if profile == "Ideal":
            return ((distance >= inner) & (distance <= outer)).astype(float)
        low_outer = np.exp(-(distance ** 2) / (2 * outer ** 2))
        low_inner = np.exp(-(distance ** 2) / (2 * inner ** 2)) if inner > 0 else np.zeros_like(distance)
        return low_outer - low_inner
    low = (distance <= cutoff).astype(float) if profile == "Ideal" else np.exp(-(distance ** 2) / (2 * cutoff ** 2))
    return low if kind == "Low-pass" else 1.0 - low


def fft_filter(image, mask):
    spectrum = np.fft.fftshift(np.fft.fft2(image))
    masked = spectrum * mask
    result = np.fft.ifft2(np.fft.ifftshift(masked)).real
    return spectrum, masked, result


def compare_convolution(image, operation, filter_size=3):
    if filter_size < 1 or filter_size % 2 == 0:
        raise ValueError("Filter size must be a positive odd integer.")
    blur = np.ones((filter_size, filter_size), dtype=float) / (filter_size ** 2)
    kernel = blur if operation == "Smooth" else -blur
    if operation == "Sharpen":
        center = filter_size // 2
        kernel[center, center] += 2.0
    spatial = ndimage.convolve(image, kernel, mode="wrap")
    padded = np.zeros_like(image, dtype=float)
    center = filter_size // 2
    for row in range(filter_size):
        for column in range(filter_size):
            padded[(row - center) % image.shape[0], (column - center) % image.shape[1]] += kernel[row, column]
    frequency = np.fft.ifft2(np.fft.fft2(image) * np.fft.fft2(padded)).real
    return spatial, frequency


def convolution_kernel(kind, width):
    if width < 1 or width % 2 == 0:
        raise ValueError("Kernel width must be a positive odd integer.")
    offsets = np.arange(width) - width // 2
    if kind == "Gaussian":
        kernel = np.exp(-(offsets ** 2) / (2 * (width / 6.0) ** 2))
    else:
        kernel = np.ones(width)
    return kernel / kernel.sum()


def place_kernel(kernel, position, length):
    """Centre a 1D kernel at a position on a periodic axis."""
    if len(kernel) > length:
        raise ValueError("Kernel cannot be longer than the signal.")
    placed = np.zeros(length)
    placed[(position + np.arange(len(kernel)) - len(kernel) // 2) % length] = kernel
    return placed


def periodic_convolve(signal, kernel):
    return ndimage.convolve1d(np.asarray(signal, dtype=float), kernel, mode="wrap")


def nyquist_filter(waves, sampling_rate):
    """Ideal anti-aliasing: silence (frequency, amplitude, phase) waves at or above half the sampling rate."""
    return [(frequency, amplitude if frequency < sampling_rate / 2 else 0.0, phase)
            for frequency, amplitude, phase in waves]


def alias_frequency(frequency, sampling_rate):
    return abs(frequency - sampling_rate * round(frequency / sampling_rate))


def sample_and_reconstruct(waves, sampling_rate, count=512):
    """Sample sine waves over one interval, then band-limited (sinc) interpolate the samples."""
    sample_times = np.arange(sampling_rate) / sampling_rate
    samples = sum(amplitude * np.sin(2 * np.pi * frequency * sample_times + phase)
                  for frequency, amplitude, phase in waves)
    return sample_times, samples, signal.resample(samples, count)


def otsu_threshold(image):
    if np.all(image == image.flat[0]):
        return float(image.flat[0])
    return float(filters.threshold_otsu(image))


def add_noise(image, noise_type="Gaussian", amount=0.1, probability=0.05, seed=42):
    rng = np.random.default_rng(seed)
    source = np.clip(np.asarray(image, dtype=np.float64), 0.0, 1.0)
    if noise_type == "None":
        return source.copy()
    if noise_type == "Gaussian":
        noisy = source + rng.normal(0.0, amount, size=source.shape)
    elif noise_type == "Speckle":
        noisy = source * (1.0 + rng.normal(0.0, amount, size=source.shape))
    else:
        noisy = source.copy()
        mask = rng.random(source.shape)
        noisy[mask < probability / 2.0] = 0.0
        noisy[mask > 1.0 - probability / 2.0] = 1.0
    return np.clip(noisy, 0.0, 1.0)


def denoise_image(image, method="Gaussian", strength=1.0, filter_size=3):
    if method == "Median":
        return ndimage.median_filter(image, size=filter_size, mode="reflect")
    if method == "Gaussian":
        return ndimage.gaussian_filter(image, sigma=max(strength, 0.05), mode="reflect")
    return ndimage.uniform_filter(image, size=filter_size, mode="reflect")


def blur_image(image, method="Gaussian", filter_size=5, sigma=1.0):
    if method == "Mean":
        return ndimage.uniform_filter(image, size=filter_size, mode="reflect")
    if method == "Median":
        return ndimage.median_filter(image, size=filter_size, mode="reflect")
    return ndimage.gaussian_filter(image, sigma=max(sigma, 0.05), mode="reflect")


def detect_edges(image, method="Sobel", filter_size=3):
    if method == "Canny":
        return feature.canny(image, sigma=1.0).astype(float)
    if method == "Laplacian":
        result = ndimage.laplace(image, mode="reflect")
    else:
        horizontal = ndimage.sobel(image, axis=0, mode="reflect")
        vertical = ndimage.sobel(image, axis=1, mode="reflect")
        result = np.hypot(horizontal, vertical)
    if filter_size > 3:
        result = ndimage.gaussian_filter(result, sigma=(filter_size - 3) / 4.0, mode="reflect")
    return normalize(result)


def threshold_segment(image, threshold=None):
    cutoff = otsu_threshold(image) if threshold is None else float(threshold)
    return (image >= cutoff).astype(float), cutoff


def find_image_contours(image, threshold=None):
    mask, cutoff = threshold_segment(image, threshold)
    contours = measure.find_contours(mask, level=0.5)
    return mask, contours, cutoff


def label_regions(mask, min_size=1):
    """Label 4-connected foreground regions; return labels and (label, area) pairs, largest first."""
    labels = measure.label(np.asarray(mask) > 0, connectivity=1)
    areas = np.bincount(labels.ravel())
    regions = [(label, int(area)) for label, area in enumerate(areas) if label and area >= min_size]
    return labels, sorted(regions, key=lambda region: region[1], reverse=True)


def region_image(image, labels, label, dim=0.15):
    """Show one region at full intensity and the rest of the image dimmed."""
    return np.where(labels == label, image, np.asarray(image, dtype=float) * dim)


def hough_lines(image, edge_sigma=1.0, peak_count=8):
    edges = feature.canny(image, sigma=edge_sigma)
    tested_angles = np.linspace(-np.pi / 2.0, np.pi / 2.0, 720, endpoint=False)
    hough, theta, distances = transform.hough_line(edges, theta=tested_angles)
    _, angles, dists = transform.hough_line_peaks(hough, theta, distances, num_peaks=peak_count)
    lines = []
    for angle, distance in zip(angles, dists):
        cos_angle = np.cos(angle)
        sin_angle = np.sin(angle)
        x0 = cos_angle * distance
        y0 = sin_angle * distance
        lines.append((x0 - 1000 * sin_angle, y0 + 1000 * cos_angle,
                      x0 + 1000 * sin_angle, y0 - 1000 * cos_angle))
    return edges, hough, lines


def hough_circles(image, radius_min=10, radius_max=50, peak_count=6):
    height, width = image.shape
    scale = min(1.0, 256.0 / max(height, width))
    small = ndimage.zoom(image, scale, mode="reflect", order=1) if scale < 1.0 else image
    edges = feature.canny(small, sigma=1.0)
    radii = np.arange(max(3, int(radius_min * scale)), max(4, int(radius_max * scale) + 1))
    accumulator = transform.hough_circle(edges, radii)
    accumulators, cx, cy, detected_radii = transform.hough_circle_peaks(accumulator, radii,
                                                                         num_peaks=peak_count,
                                                                         total_num_peaks=peak_count)
    if scale < 1.0:
        cx = cx / scale
        cy = cy / scale
        detected_radii = detected_radii / scale
    return edges, accumulators, list(zip(cx, cy, detected_radii))


def geometric_transform(image, operation="Rotate", angle=0.0, scale=1.0, offset_x=0, offset_y=0):
    if operation == "Rotate":
        return ndimage.rotate(image, angle=angle, reshape=False, mode="constant", cval=0.0, order=1)
    if operation == "Scale":
        zoom = max(float(scale), 0.1)
        scaled = ndimage.zoom(image, zoom=zoom, mode="constant", cval=0.0, order=1)
        result = np.zeros_like(image, dtype=float)
        source_center = np.array(scaled.shape) // 2
        target_center = np.array(image.shape) // 2
        start = target_center - source_center
        end = start + scaled.shape
        source_slices = tuple(slice(max(0, -start[axis]), min(scaled.shape[axis], image.shape[axis] - start[axis])) for axis in range(2))
        target_slices = tuple(slice(max(0, start[axis]), min(image.shape[axis], end[axis])) for axis in range(2))
        result[target_slices] = scaled[source_slices]
        return result
    if operation in ("Mirror horizontally", "Flip horizontal"):
        return np.fliplr(image)
    if operation in ("Mirror vertically", "Flip vertical"):
        return np.flipud(image)
    return ndimage.shift(image, shift=(offset_y, offset_x), mode="constant", cval=0.0, order=1)