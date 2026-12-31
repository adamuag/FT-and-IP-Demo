classdef ImageProcessingFunctionsTest < matlab.unittest.TestCase
    % Unit tests for ImageProcessingFunctions and readNPY.
    % Run with: results = runtests('ImageProcessingFunctionsTest')

    properties (TestParameter)
        maskType = {'Low-pass', 'High-pass', 'Band-pass'}
        maskShape = {'Ideal', 'Gaussian'}
        maskSize = struct('even', [32 48], 'odd', [31 29])
        kernelSize = {3, 5}
        operation = {'Smooth', 'Sharpen'}
        noiseType = {'Gaussian', 'Salt & pepper', 'Speckle'}
        filterMethod = {'Gaussian', 'Median', 'Mean'}
        edgeMethod = {'Sobel', 'Laplacian', 'Canny'}
        scaleFactor = {0.5, 1, 1.5}
        npyType = {'double', 'single', 'int16', 'uint8'}
    end

    methods (TestClassSetup)
        function addSourceToPath(testCase)
            folder = fileparts(mfilename('fullpath'));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(folder));
        end
    end

    methods (TestMethodSetup)
        function preserveRandomState(testCase)
            state = rng;
            testCase.addTeardown(@() rng(state));
        end
    end

    methods (Test)
        %% normalize01 and toGrayscale
        function normalizeMapsRangeToUnitInterval(testCase)
            y = ImageProcessingFunctions.normalize01(int16([-10 0; 10 30]));
            testCase.verifyClass(y, 'double');
            testCase.verifyEqual(y, [0 0.25; 0.5 1], 'AbsTol', 1e-12);
        end

        function normalizeConstantImageGivesZeros(testCase)
            testCase.verifyEqual(ImageProcessingFunctions.normalize01(7*ones(4, 5)), zeros(4, 5));
        end

        function grayscaleKeepsTwoDimensionalValues(testCase)
            x = uint8(magic(4));
            testCase.verifyEqual(ImageProcessingFunctions.toGrayscale(x), double(x));
        end

        function grayscaleUsesLuminanceOfColorImage(testCase)
            rgb = zeros(1, 3, 3);
            rgb(1, 1, 1) = 1;
            rgb(1, 2, 2) = 1;
            rgb(1, 3, 3) = 1;
            y = ImageProcessingFunctions.toGrayscale(rgb);
            testCase.verifyEqual(y, [0.2989 0.5870 0.1140], 'AbsTol', 1e-3);
        end

        function grayscaleIgnoresAlphaChannel(testCase)
            rgb = rand(6, 7, 3);
            rgba = cat(3, rgb, zeros(6, 7));
            testCase.verifyEqual(ImageProcessingFunctions.toGrayscale(rgba), ...
                ImageProcessingFunctions.toGrayscale(rgb), 'AbsTol', 1e-12);
        end

        %% Fourier filtering
        function maskIsBoundedAndMatchesImageSize(testCase, maskType, maskShape, maskSize)
            mask = ImageProcessingFunctions.frequencyMask(maskSize, maskType, maskShape, 8, 4);
            testCase.verifySize(mask, maskSize);
            testCase.verifyGreaterThanOrEqual(mask, 0);
            testCase.verifyLessThanOrEqual(mask, 1);
        end

        function maskIsCentredOnZeroFrequency(testCase, maskSize)
            % fftshift puts the zero frequency at floor(n/2)+1.
            [~, D] = ImageProcessingFunctions.frequencyMask(maskSize, 'Low-pass', 'Ideal', 8, 4);
            centre = floor(maskSize/2) + 1;
            testCase.verifyEqual(D(centre(1), centre(2)), 0);
        end

        function lowAndHighPassAreComplementary(testCase, maskShape)
            low = ImageProcessingFunctions.frequencyMask([32 32], 'Low-pass', maskShape, 7, 1);
            high = ImageProcessingFunctions.frequencyMask([32 32], 'High-pass', maskShape, 7, 1);
            testCase.verifyEqual(low + high, ones(32), 'AbsTol', 1e-12);
        end

        function idealBandPassSelectsRing(testCase)
            [mask, D] = ImageProcessingFunctions.frequencyMask([64 64], 'Band-pass', 'Ideal', 10, 4);
            testCase.verifyEqual(mask, double(D >= 8 & D <= 12));
        end

        function allPassMaskReconstructsImage(testCase, maskSize)
            image = reshape(linspace(0, 1, prod(maskSize)), maskSize);
            [spectrum, masked, filtered] = ImageProcessingFunctions.fftFilter(image, ones(maskSize));
            testCase.verifyEqual(masked, spectrum);
            testCase.verifyEqual(filtered, image, 'AbsTol', 1e-12);
        end

        function dcOnlyMaskGivesImageMean(testCase, maskSize)
            image = reshape(linspace(0, 1, prod(maskSize)).^2, maskSize);
            mask = zeros(maskSize);
            centre = floor(maskSize/2) + 1;
            mask(centre(1), centre(2)) = 1;
            [~, ~, filtered] = ImageProcessingFunctions.fftFilter(image, mask);
            testCase.verifyEqual(filtered, mean(image(:))*ones(maskSize), 'AbsTol', 1e-12);
        end

        %% Convolution, noise and filtering
        function spatialAndFrequencyConvolutionAgree(testCase, operation, kernelSize)
            image = reshape(mod(1:31*29, 17)/16, 31, 29);
            [spatial, frequency] = ImageProcessingFunctions.compareConvolution(image, operation, kernelSize);
            testCase.verifyEqual(frequency, spatial, 'AbsTol', 1e-12);
        end

        function convolutionPreservesConstantImage(testCase, operation, kernelSize)
            image = 0.4*ones(16);
            spatial = ImageProcessingFunctions.compareConvolution(image, operation, kernelSize);
            testCase.verifyEqual(spatial, image, 'AbsTol', 1e-12);
        end

        function noiseIsReproducibleAndBounded(testCase, noiseType)
            image = repmat(linspace(0, 1, 32), 32, 1);
            first = ImageProcessingFunctions.addNoise(image, noiseType, 0.1, 0.1, 42);
            second = ImageProcessingFunctions.addNoise(image, noiseType, 0.1, 0.1, 42);
            testCase.verifyEqual(first, second);
            testCase.verifyNotEqual(first, image);
            testCase.verifyGreaterThanOrEqual(first, 0);
            testCase.verifyLessThanOrEqual(first, 1);
        end

        function unknownNoiseTypeReturnsNormalizedImage(testCase)
            image = [0 5; 10 20];
            noisy = ImageProcessingFunctions.addNoise(image, 'None', 0.1, 0.1, 1);
            testCase.verifyEqual(noisy, image/20, 'AbsTol', 1e-12);
        end

        function filtersPreserveConstantImage(testCase, filterMethod)
            image = 0.6*ones(12, 15);
            denoised = ImageProcessingFunctions.denoiseImage(image, filterMethod, 1, 3);
            blurred = ImageProcessingFunctions.blurImage(image, filterMethod, 3, 1);
            testCase.verifyEqual(denoised, image, 'AbsTol', 1e-12);
            testCase.verifyEqual(blurred, image, 'AbsTol', 1e-12);
        end

        function medianFilterRemovesIsolatedImpulse(testCase)
            image = zeros(9);
            image(5, 5) = 1;
            testCase.verifyEqual(ImageProcessingFunctions.denoiseImage(image, 'Median', 1, 3), zeros(9));
        end

        %% Edges and geometry
        function edgesLocateVerticalStep(testCase, edgeMethod)
            image = zeros(32);
            image(:, 17:end) = 1;
            result = ImageProcessingFunctions.detectEdges(image, edgeMethod, 1);
            testCase.verifySize(result, size(image));
            testCase.verifyGreaterThan(max(result(16, 15:18)), 0);
            testCase.verifyEqual(result(16, 8), 0, 'AbsTol', 1e-12);
        end

        function mirrorOperationsFlipImage(testCase)
            image = reshape(0:11, 3, 4)/11;
            horizontal = ImageProcessingFunctions.geometricTransform(image, 'Mirror horizontally', 0, 1, 0, 0);
            vertical = ImageProcessingFunctions.geometricTransform(image, 'Mirror vertically', 0, 1, 0, 0);
            testCase.verifyEqual(horizontal, fliplr(image), 'AbsTol', 1e-12);
            testCase.verifyEqual(vertical, flipud(image), 'AbsTol', 1e-12);
        end

        function rotateByNinetyDegrees(testCase)
            image = reshape(0:24, 5, 5)/24;
            result = ImageProcessingFunctions.geometricTransform(image, 'Rotate', 90, 1, 0, 0);
            testCase.verifyEqual(result, rot90(image), 'AbsTol', 1e-10);
        end

        function scaleKeepsOriginalSize(testCase, scaleFactor)
            image = checkerboard(4);
            result = ImageProcessingFunctions.geometricTransform(image, 'Scale', 0, scaleFactor, 0, 0);
            testCase.verifySize(result, size(image));
        end

        function translateShiftsAndFillsWithZero(testCase)
            image = zeros(8);
            image(3, 3) = 1;
            result = ImageProcessingFunctions.geometricTransform(image, 'Translate', 0, 1, 2, 1);
            expected = zeros(8);
            expected(4, 5) = 1;
            testCase.verifyEqual(result, expected, 'AbsTol', 1e-12);
        end

        %% Segmentation and Hough transforms
        function manualThresholdIsInclusive(testCase)
            [mask, cutoff] = ImageProcessingFunctions.thresholdSegment([0.2 0.5 0.8], 0.5, 'Manual');
            testCase.verifyEqual(mask, [false true true]);
            testCase.verifyEqual(cutoff, 0.5);
        end

        function otsuSeparatesBimodalImage(testCase)
            image = [0.1*ones(10, 5), 0.9*ones(10, 5)];
            [mask, cutoff] = ImageProcessingFunctions.thresholdSegment(image, 0, 'Otsu');
            testCase.verifyGreaterThan(cutoff, 0.1);
            testCase.verifyLessThan(cutoff, 0.9);
            testCase.verifyEqual(mask, image > 0.5);
        end

        function contoursAreFoundPerObject(testCase)
            mask = false(20);
            mask(2:6, 2:6) = true;
            mask(10:15, 10:15) = true;
            testCase.verifyNumElements(ImageProcessingFunctions.findContours(mask), 2);
            testCase.verifyEmpty(ImageProcessingFunctions.findContours(false(20)));
        end

        function houghLinesDetectsHorizontalLine(testCase)
            image = zeros(64);
            image(32:end, :) = 1;
            [edges, lines] = ImageProcessingFunctions.houghLines(image, 1, 1);
            testCase.verifySize(edges, size(image));
            testCase.assertNumElements(lines, 1);
            testCase.verifyEqual([lines.point1(2), lines.point2(2)], [32 32], 'AbsTol', 2);
        end

        function houghLinesGivesFiniteEndpointsForVerticalLine(testCase)
            image = zeros(64);
            image(:, 32:end) = 1;
            [~, lines] = ImageProcessingFunctions.houghLines(image, 1, 1);
            testCase.assertNumElements(lines, 1);
            testCase.verifyTrue(all(isfinite([lines.point1, lines.point2])));
        end

        function houghCirclesDetectsDisk(testCase)
            [x, y] = meshgrid(1:100, 1:100);
            image = double((x - 50).^2 + (y - 45).^2 <= 20^2);
            [~, circles] = ImageProcessingFunctions.houghCircles(image, 15, 25, 1);
            testCase.assertSize(circles, [1 3]);
            testCase.verifyEqual(circles, [50 45 20], 'AbsTol', 2);
        end

        function houghCirclesReturnsEmptyForBlankImage(testCase)
            [~, circles] = ImageProcessingFunctions.houghCircles(zeros(64), 10, 20, 3);
            testCase.verifySize(circles, [0 3]);
        end

        %% readNPY
        function readNpyReadsTwoDimensionalArray(testCase, npyType)
            expected = cast(reshape(1:12, 3, 4), npyType);
            file = testCase.writeNpy(expected);
            testCase.verifyEqual(readNPY(file), expected);
        end

        function readNpyReadsThreeDimensionalArray(testCase)
            expected = reshape(1:24, 2, 3, 4);
            file = testCase.writeNpy(expected);
            testCase.verifyEqual(readNPY(file), expected);
        end

        function readNpyRejectsInvalidFile(testCase)
            file = testCase.temporaryFile();
            fid = fopen(file, 'w');
            fwrite(fid, 'not an npy file');
            fclose(fid);
            testCase.verifyError(@() readNPY(file), ?MException);
        end
    end

    methods (Access = private)
        function file = temporaryFile(testCase)
            fixture = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
            file = fullfile(fixture.Folder, 'array.npy');
        end

        function file = writeNpy(testCase, data)
            % Writes an NPY 1.0 file (little-endian, C order) as NumPy would.
            codes = struct('double', '<f8', 'single', '<f4', 'int16', '<i2', 'uint8', '|u1');
            shape = sprintf('%d, ', size(data));
            header = sprintf('{''descr'': ''%s'', ''fortran_order'': False, ''shape'': (%s), }', ...
                codes.(class(data)), shape(1:end-2));
            header = [header, repmat(' ', 1, mod(-(numel(header) + 11), 64)), newline];
            ordered = permute(data, ndims(data):-1:1);

            file = testCase.temporaryFile();
            fid = fopen(file, 'w', 'l');
            closer = onCleanup(@() fclose(fid));
            fwrite(fid, [147, double('NUMPY'), 1, 0], 'uint8');
            fwrite(fid, numel(header), 'uint16');
            fwrite(fid, header, 'uint8');
            fwrite(fid, ordered(:), class(data));
        end
    end
end
