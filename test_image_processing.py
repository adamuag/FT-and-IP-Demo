import io
import unittest

import numpy as np
from PIL import Image

from image_processing import (
    add_noise,
    blur_image,
    compare_convolution,
    denoise_image,
    detect_edges,
    fft_filter,
    frequency_mask,
    geometric_transform,
    threshold_segment,
    find_image_contours,
    hough_lines,
    hough_circles,
    load_image,
    normalize,
    otsu_threshold,
    convolution_kernel,
    place_kernel,
    periodic_convolve,
    nyquist_filter,
    alias_frequency,
    sample_and_reconstruct,
    label_regions,
    region_image,
)


class ImageProcessingTests(unittest.TestCase):
    def test_load_grayscale_and_volume(self):
        png = io.BytesIO()
        Image.fromarray(np.arange(20, dtype=np.uint8).reshape(4, 5)).save(png, format="PNG")
        self.assertEqual(load_image(png.getvalue(), "image.png").shape, (4, 5))
        npy = io.BytesIO()
        np.save(npy, np.arange(120).reshape(2, 3, 4, 5))
        self.assertEqual(load_image(npy.getvalue(), "volume.npy").shape, (2, 3, 4, 5))

    def test_reject_invalid_array(self):
        npy = io.BytesIO()
        np.save(npy, np.array([[float("nan")]]))
        with self.assertRaises(ValueError):
            load_image(npy.getvalue(), "bad.npy")

    def test_masks_and_identity_filter(self):
        image = np.arange(35, dtype=float).reshape(5, 7)
        low = frequency_mask(image.shape, "Low-pass", "Ideal", 1, 2)
        high = frequency_mask(image.shape, "High-pass", "Ideal", 1, 2)
        np.testing.assert_array_equal(low + high, np.ones_like(image))
        self.assertEqual(low[2, 3], 1)
        for profile in ("Ideal", "Gaussian"):
            band = frequency_mask(image.shape, "Band-pass", profile, 2, 2)
            self.assertTrue(np.all((band >= 0) & (band <= 1)))
        _, _, result = fft_filter(image, np.ones_like(image))
        np.testing.assert_allclose(result, image, atol=1e-12)

    def test_spatial_matches_frequency_with_small_and_odd_shapes(self):
        random = np.random.default_rng(42)
        for shape in ((1, 1), (2, 3), (7, 8), (9, 11)):
            for operation in ("Smooth", "Sharpen"):
                for filter_size in (3, 5, 7, 9):
                    spatial, frequency = compare_convolution(random.random(shape), operation, filter_size)
                    np.testing.assert_allclose(spatial, frequency, atol=1e-12)

    def test_periodic_convolution_matches_frequency_product(self):
        values = np.random.default_rng(1).random(64)
        for kind in ("Moving average", "Gaussian"):
            kernel = convolution_kernel(kind, 9)
            self.assertAlmostEqual(kernel.sum(), 1.0)
            expected = np.fft.ifft(np.fft.fft(values) * np.fft.fft(place_kernel(kernel, 0, 64))).real
            np.testing.assert_allclose(periodic_convolve(values, kernel), expected, atol=1e-12)
        with self.assertRaises(ValueError):
            convolution_kernel("Gaussian", 4)

    def test_nyquist_filter_prevents_aliasing(self):
        waves = [(3, 1.0, 0.0), (10, 0.5, 0.3), (15, 0.5, 0.0)]
        self.assertEqual([amplitude for _, amplitude, _ in nyquist_filter(waves, 20)], [1.0, 0.0, 0.0])
        self.assertEqual(alias_frequency(15, 20), 5)
        dense = np.arange(512) / 512
        for sampled, expected_frequency in ((nyquist_filter(waves[2:], 20), None), (waves[2:], 5)):
            _, samples, reconstructed = sample_and_reconstruct(sampled, 20)
            self.assertEqual(len(samples), 20)
            expected = 0 * dense if expected_frequency is None else -0.5 * np.sin(2 * np.pi * expected_frequency * dense)
            np.testing.assert_allclose(reconstructed, expected, atol=1e-12)

    def test_constant_threshold_and_normalization(self):
        image = np.full((3, 3), 5)
        np.testing.assert_array_equal(normalize(image), np.zeros_like(image))
        self.assertEqual(otsu_threshold(image), 5.0)

    def test_add_noise_types(self):
        image = np.full((12, 12), 0.5)
        gaussian = add_noise(image, "Gaussian", 0.1, 0.05, 42)
        speckle = add_noise(image, "Speckle", 0.1, 0.05, 42)
        impulse = add_noise(image, "Salt & pepper", 0.1, 0.20, 42)
        unchanged = add_noise(image, "None", 0.1, 0.05, 42)
        self.assertEqual(gaussian.shape, image.shape)
        self.assertEqual(speckle.shape, image.shape)
        self.assertTrue(np.any(impulse != image))
        np.testing.assert_array_equal(unchanged, image)
        for noisy in (gaussian, speckle, impulse):
            self.assertTrue(np.all((noisy >= 0) & (noisy <= 1)))

    def test_segmentation_methods(self):
        image = np.zeros((64, 64), dtype=float)
        image[16:48, 16:48] = 1.0
        mask, cutoff = threshold_segment(image, 0.5)
        np.testing.assert_array_equal(mask[16:48, 16:48], 1.0)
        np.testing.assert_array_equal(mask[:16], 0.0)
        self.assertEqual(cutoff, 0.5)
        _, contours, _ = find_image_contours(image, 0.5)
        self.assertGreaterEqual(len(contours), 1)
        edges, _, lines = hough_lines(image, 1.0, 4)
        self.assertEqual(edges.shape, image.shape)
        circles_edges, _, circles = hough_circles(image, 8, 20, 3)
        self.assertEqual(circles_edges.shape, image.shape)
        self.assertIsInstance(circles, list)

    def test_regions_are_separated_sorted_and_filtered(self):
        mask = np.zeros((6, 6))
        mask[0, 0] = mask[1, 1] = 1  # diagonal neighbours are separate regions
        mask[3:6, 3:6] = 1
        labels, regions = label_regions(mask)
        self.assertEqual([area for _, area in regions], [9, 1, 1])
        _, large = label_regions(mask, 2)
        self.assertEqual(len(large), 1)
        shown = region_image(np.ones((6, 6)), labels, regions[0][0], dim=0.25)
        np.testing.assert_array_equal(shown[3:6, 3:6], 1.0)
        self.assertEqual(shown[0, 0], 0.25)

    def test_new_image_operations(self):
        image = np.arange(64, dtype=float).reshape(8, 8) / 64
        for method in ("Gaussian", "Median", "Mean"):
            self.assertEqual(denoise_image(image, method, 1.0, 3).shape, image.shape)
        for method in ("Gaussian", "Mean", "Median"):
            self.assertEqual(blur_image(image, method, 5, 1.0).shape, image.shape)
        for method in ("Sobel", "Laplacian", "Canny"):
            self.assertEqual(detect_edges(image, method, 3).shape, image.shape)
        self.assertEqual(geometric_transform(image, "Rotate", 30).shape, image.shape)
        self.assertEqual(geometric_transform(image, "Scale", scale=0.5).shape, image.shape)
        np.testing.assert_array_equal(geometric_transform(image, "Mirror horizontally"), np.fliplr(image))
        np.testing.assert_array_equal(geometric_transform(image, "Mirror vertically"), np.flipud(image))
        np.testing.assert_array_equal(geometric_transform(image, "Flip horizontal"), np.fliplr(image))
        np.testing.assert_array_equal(geometric_transform(image, "Flip vertical"), np.flipud(image))


if __name__ == "__main__":
    unittest.main()