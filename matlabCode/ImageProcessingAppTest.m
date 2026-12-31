classdef ImageProcessingAppTest < matlab.unittest.TestCase
    % Drives every page and option of ImageProcessingApp.
    % Run with: results = runtests('ImageProcessingAppTest')

    properties
        App
    end

    methods (TestClassSetup)
        function addSourceToPath(testCase)
            folder = fileparts(mfilename('fullpath'));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(folder));
        end
    end

    methods (TestMethodSetup)
        function openApp(testCase)
            try
                probe = uifigure('Visible','off');
                delete(probe);
            catch err
                testCase.assumeFail(['No display available: ' err.message]);
            end
            testCase.App = ImageProcessingApp;
            testCase.addTeardown(@() delete(testCase.App));
        end
    end

    methods (Test)
        function fourierFilteringControlsWork(testCase)
            testCase.verifyEqual(char(testCase.control('width').Enable), 'off');
            testCase.choose('kind', 'Band-pass');
            testCase.verifyEqual(char(testCase.control('width').Enable), 'on');
            testCase.choose('profile', 'Gaussian');
            testCase.choose('cutoff', 12.34);
            testCase.verifyEqual(testCase.control('cutoff').Value, 12.3, 'AbsTol', 1e-9);
            testCase.verifySubstring(testCase.control('filterNote').Text, 'ring of frequencies');
        end

        function intuitionControlsAndAnimationsWork(testCase)
            testCase.openPage('Fourier intuition');
            testCase.choose('frequency1', 15);
            testCase.verifySubstring(testCase.control('aliasMessages').Text, 'aliases to 5 cycles');
            testCase.choose('nyquistFilter', true);
            testCase.verifySubstring(testCase.control('aliasMessages').Text, 'removed by the filter');
            testCase.choose('samplingRate', 80);
            testCase.verifyEmpty(strtrim(char(testCase.control('aliasMessages').Text)));
            testCase.choose('kernel', 'Gaussian');
            testCase.choose('kernelWidth', 20);
            testCase.verifyEqual(mod(testCase.control('kernelWidth').Value, 2), 1);
            for name = {'Sweep', 'Convolution'}
                testCase.press(['play' name{1}]);
                pause(0.6);
                testCase.verifyNumElements(timerfindall, 1);
                testCase.press(['pause' name{1}]);
                testCase.verifyEmpty(timerfindall);
            end
        end

        function intensityTabsWork(testCase)
            testCase.openPage('Intensity & filtering');
            testCase.choose('gamma', 0.5);
            testCase.choose('thresholdMethod', 'Otsu');
            testCase.verifySubstring(testCase.control('thresholdCaption').Text, 'Threshold: 0.');
            testCase.choose('compareOperation', 'Sharpen');
            testCase.choose('compareSize', '9');
            testCase.verifySubstring(testCase.control('maxDifference').Text, 'Maximum absolute difference');
        end

        function everyImageOperationRuns(testCase)
            testCase.openPage('Intensity & filtering');
            for noise = {'Gaussian', 'Salt & pepper', 'Speckle', 'None'}
                testCase.choose('noiseType', noise{1});
            end
            for method = {'Gaussian', 'Median', 'Mean'}
                testCase.choose('method', method{1});
            end
            operations = {'Blurring', {'Gaussian', 'Mean', 'Median'}; ...
                'Edge detection', {'Sobel', 'Laplacian', 'Canny'}; ...
                'Geometric transform', {'Rotate', 'Scale', 'Mirror horizontally', 'Mirror vertically', 'Translate'}};
            for k = 1:size(operations, 1)
                testCase.choose('operation', operations{k, 1});
                for method = operations{k, 2}
                    testCase.choose('method', method{1});
                    testCase.verifySubstring(testCase.control('operationNote').Text, method{1});
                end
            end
            testCase.choose('offsetX', 20);
            testCase.choose('operation', 'Denoising');
        end

        function segmentationMethodsShowRegionsAndShapes(testCase)
            testCase.openPage('Intensity & filtering');
            testCase.verifyNotEmpty(testCase.control('region'));
            testCase.choose('minRegion', numel(imread('cameraman.tif')));
            testCase.verifySubstring(testCase.control('regionInfo').Text, 'No regions');
            testCase.choose('minRegion', 1);
            testCase.verifyNumElements(testCase.control('region'), 12);
            testCase.choose('regionPage', 2);
            testCase.verifySubstring(testCase.control('regionInfo').Text, 'page 2 of');
            testCase.choose('segmentation', 'Contours');
            testCase.verifySubstring(testCase.control('segmentationCaption').Text, 'contours found');
            testCase.choose('segmentation', 'Hough transform');
            testCase.verifyEmpty(testCase.control('region'));
            testCase.verifySubstring(testCase.control('segmentationCaption').Text, 'line peaks');
            testCase.choose('houghFeature', 'Circles');
            testCase.verifySubstring(testCase.control('segmentationCaption').Text, 'circle peaks');
            testCase.choose('segmentation', 'Threshold');
            testCase.verifyNotEmpty(testCase.control('region'));
        end

        function colourImagesAndVolumesCanBeOpened(testCase)
            fixture = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
            colour = fullfile(fixture.Folder, 'colour.png');
            imwrite(uint8(randi(255, 20, 24, 3)), colour, 'Alpha', uint8(randi(255, 20, 24)));
            testCase.App.openFile(colour);
            testCase.verifySubstring(testCase.control('info').Text, '20, 24, 4');
            testCase.choose('grayscale', true);
            testCase.choose('layout', 'Volume (Z, Y, X)');

            volume = rand(3, 4, 16, 18); %#ok<NASGU>
            file = fullfile(fixture.Folder, 'volume.mat');
            save(file, 'volume');
            testCase.App.openFile(file);
            testCase.choose('frame', 2);
            testCase.choose('slice', 3);
            for page = testCase.App.Nav.Items
                testCase.openPage(page{1});
            end
        end
    end

    methods (Access = private)
        function handle = control(testCase, tag)
            handle = findall(testCase.App.UIFigure, 'Tag', tag);
        end

        function choose(testCase, tag, value)
            handle = testCase.control(tag);
            testCase.assertNumElements(handle, 1, tag);
            handle.Value = value;
            handle.ValueChangedFcn(handle, []);
            drawnow;
        end

        function press(testCase, tag)
            handle = testCase.control(tag);
            handle.ButtonPushedFcn(handle, []);
        end

        function openPage(testCase, name)
            testCase.App.Nav.Value = name;
            testCase.App.Nav.ValueChangedFcn(testCase.App.Nav, []);
            drawnow;
        end
    end
end
