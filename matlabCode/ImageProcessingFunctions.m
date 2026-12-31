classdef ImageProcessingFunctions
    methods (Static)
        function x = normalize01(x)
            x = double(x);
            mn = min(x(:)); mx = max(x(:));
            if mx == mn
                x = zeros(size(x));
            else
                x = (x-mn)/(mx-mn);
            end
        end

        function tf = isColor(x)
            tf = ndims(x) == 3 && any(size(x,3) == [3 4]);
        end

        function x = toGrayscale(x)
            if ImageProcessingFunctions.isColor(x)
                rgb = ImageProcessingFunctions.normalize01(x(:,:,1:3));
                % Same luminance weights as skimage.color.rgb2gray in the Python app.
                x = 0.2125*rgb(:,:,1) + 0.7154*rgb(:,:,2) + 0.0721*rgb(:,:,3);
            else
                x = double(squeeze(x));
            end
        end

        function rgb = displayRGB(x)
            % Colour image scaled to [0,1], with any alpha channel composited on white.
            rgb = ImageProcessingFunctions.normalize01(x(:,:,1:3));
            if size(x,3) == 4
                alpha = double(x(:,:,4));
                if isinteger(x), alpha = alpha/double(intmax(class(x))); end
                alpha = min(max(alpha,0),1);
                rgb = rgb.*alpha + (1-alpha);
            end
        end

        function data = loadImage(file)
            [~,~,ext] = fileparts(file);
            switch lower(ext)
                case '.npy'
                    data = readNPY(file);
                case '.mat'
                    contents = load(file); names = fieldnames(contents);
                    if isempty(names), error('The MAT file contains no variables.'); end
                    data = contents.(names{1});
                otherwise
                    [data,map,alpha] = imread(file);
                    if ~isempty(map), data = im2uint8(ind2rgb(data(:,:,1),map)); end
                    if ~isempty(alpha), data = cat(3,data,cast(alpha,class(data))); end
                    info = imfinfo(file);
                    if isfield(info,'Orientation') && ~isempty(info(1).Orientation)
                        data = ImageProcessingFunctions.applyOrientation(data,info(1).Orientation);
                    end
            end
            if ndims(data) > 4 || isempty(data) || isvector(data)
                error('Expected a non-empty 2D, 3D, or 4D image array.');
            end
            if ~(isnumeric(data) || islogical(data))
                error('Image data must be numeric or boolean.');
            end
            if ~isreal(data) || any(~isfinite(data(:)))
                error('Image data must contain only finite, real values.');
            end
        end

        function x = applyOrientation(x, orientation)
            % Undo the EXIF orientation tag (1-8).
            switch orientation
                case 2, x = flip(x,2);
                case 3, x = rot90(x,2);
                case 4, x = flip(x,1);
                case 5, x = permute(x,[2 1 3]);
                case 6, x = rot90(x,-1);
                case 7, x = rot90(permute(x,[2 1 3]),2);
                case 8, x = rot90(x,1);
            end
        end

        function [mask, D] = frequencyMask(sz, type, shape, d0, width)
            [rows, cols] = deal(sz(1), sz(2));
            [Y, X] = ndgrid((0:rows-1)-floor(rows/2), (0:cols-1)-floor(cols/2));
            D = sqrt(Y.^2 + X.^2);
            d0 = max(d0, eps); width = max(width, eps);
            switch type
                case 'Low-pass'
                    if strcmp(shape,'Ideal')
                        mask = double(D <= d0);
                    else
                        mask = exp(-(D.^2)/(2*d0^2));
                    end
                case 'High-pass'
                    if strcmp(shape,'Ideal')
                        mask = double(D > d0);
                    else
                        mask = 1-exp(-(D.^2)/(2*d0^2));
                    end
                otherwise
                    inner = max(0,d0-width/2); outer = d0+width/2;
                    if strcmp(shape,'Ideal')
                        mask = double(D >= inner & D <= outer);
                    else
                        a = exp(-(D.^2)/(2*outer^2));
                        b = zeros(size(D));
                        if inner > 0
                            b = exp(-(D.^2)/(2*inner^2));
                        end
                        mask = max(a-b,0);
                    end
            end
        end

        function [spectrum, masked, filtered] = fftFilter(image, mask)
            spectrum = fftshift(fft2(double(image)));
            masked = spectrum .* mask;
            filtered = real(ifft2(ifftshift(masked)));
        end

        function [spatial, frequency] = compareConvolution(image, operation, n)
            kernel = ones(n,n)/(n*n);
            if strcmp(operation,'Sharpen')
                kernel = -kernel;
                kernel((n+1)/2,(n+1)/2) = kernel((n+1)/2,(n+1)/2)+2;
            end
            spatial = imfilter(image,kernel,'conv','circular');
            % Wrap the kernel around the origin; kernels larger than the image accumulate.
            [r, c] = ndgrid(0:n-1, 0:n-1);
            half = (n-1)/2;
            padded = accumarray([mod(r(:)-half,size(image,1))+1, mod(c(:)-half,size(image,2))+1], ...
                kernel(:), [size(image,1), size(image,2)]);
            frequency = real(ifft2(fft2(image).*fft2(padded)));
        end

        function noisy = addNoise(image, noiseType, amount, probability, seed)
            rng(seed,'twister'); image = ImageProcessingFunctions.normalize01(image);
            switch noiseType
                case 'Gaussian'
                    noisy = image + amount*randn(size(image));
                case 'Salt & pepper'
                    noisy = image;
                    draw = rand(size(image));
                    noisy(draw < probability/2) = 0;
                    noisy(draw > 1-probability/2) = 1;
                case 'Speckle'
                    noisy = image.*(1 + amount*randn(size(image)));
                otherwise
                    noisy = image;
            end
            noisy = min(max(noisy,0),1);
        end

        function result = denoiseImage(image, method, sigma, n)
            switch method
                case 'Gaussian'
                    result = ImageProcessingFunctions.gaussianFilter(image,sigma);
                case 'Median'
                    result = medfilt2(image,[n n],'symmetric');
                otherwise
                    result = imfilter(image,ones(n,n)/(n*n),'conv','symmetric');
            end
        end

        function result = blurImage(image, method, n, sigma)
            result = ImageProcessingFunctions.denoiseImage(image,method,sigma,n);
        end

        function result = gaussianFilter(image, sigma)
            sigma = max(sigma,0.05);
            % Truncate at 4 sigma, as scipy.ndimage.gaussian_filter does.
            result = imgaussfilt(image,sigma,'Padding','symmetric','FilterSize',2*floor(4*sigma+0.5)+1, ...
                'FilterDomain','spatial');
        end

        function result = detectEdges(image, method, filterSize)
            switch method
                case 'Canny'
                    result = double(edge(image,'canny',[],1));
                    return
                case 'Laplacian'
                    result = imfilter(image,[0 1 0;1 -4 1;0 1 0],'conv','symmetric');
                otherwise
                    Gx = imfilter(image,[-1 0 1;-2 0 2;-1 0 1],'symmetric');
                    Gy = imfilter(image,[1 2 1;0 0 0;-1 -2 -1],'symmetric');
                    result = hypot(Gx,Gy);
            end
            if filterSize > 3
                result = ImageProcessingFunctions.gaussianFilter(result,(filterSize-3)/4);
            end
            result = ImageProcessingFunctions.normalize01(result);
        end

        function result = geometricTransform(image, operation, angle, scale, dx, dy)
            switch operation
                case 'Rotate'
                    % Bilinear, using the coordinate mapping of scipy.ndimage.rotate.
                    centre = (size(image)+1)/2;
                    [column,row] = meshgrid((1:size(image,2))-centre(2), (1:size(image,1))-centre(1));
                    result = ImageProcessingFunctions.sampleBilinear(image, ...
                        cosd(angle)*row + sind(angle)*column + centre(1), ...
                        -sind(angle)*row + cosd(angle)*column + centre(2));
                case 'Scale'
                    % Corner-aligned zoom (as scipy.ndimage.zoom), then centred pad or crop.
                    inputSize = size(image);
                    outputSize = max(round(inputSize*max(scale,0.1)),1);
                    step = (inputSize-1)./max(outputSize-1,1);
                    [column,row] = meshgrid((0:outputSize(2)-1)*step(2)+1, (0:outputSize(1)-1)*step(1)+1);
                    scaled = ImageProcessingFunctions.sampleBilinear(image,row,column);
                    offset = floor(inputSize/2) - floor(outputSize/2);
                    result = zeros(inputSize);
                    rows = max(1,offset(1)+1):min(inputSize(1),offset(1)+outputSize(1));
                    columns = max(1,offset(2)+1):min(inputSize(2),offset(2)+outputSize(2));
                    result(rows,columns) = scaled(rows-offset(1), columns-offset(2));
                case 'Mirror horizontally'
                    result = fliplr(image);
                case 'Mirror vertically'
                    result = flipud(image);
                otherwise
                    result = imtranslate(image,[dx,dy],'FillValues',0);
            end
            result = ImageProcessingFunctions.normalize01(result);
        end

        function result = sampleBilinear(image, row, column)
            % Sample at fractional pixel positions; positions outside the image give zero.
            snap = @(v) v + (round(v)-v).*(abs(v-round(v)) < 1e-9);
            result = interp2(double(image), snap(column), snap(row), 'linear', 0);
        end

        function [mask, cutoff] = thresholdSegment(image, thresholdValue, mode)
            if strcmp(mode,'Otsu')
                cutoff = graythresh(image);
            else
                cutoff = thresholdValue;
            end
            mask = image >= cutoff;
        end

        function contours = findContours(mask)
            contours = bwboundaries(mask);
        end

        function [labels, regions] = labelRegions(mask, minSize)
            % 4-connected regions; regions holds [label area] rows, largest first.
            % Labelling the transpose numbers the regions in row-major order, as in Python.
            labels = bwlabel(mask.' > 0, 4).';
            areas = accumarray(labels(labels > 0), 1, [max(labels(:)) 1]);
            [areas, order] = sort(areas, 'descend');
            keep = areas >= minSize;
            regions = [order(keep), areas(keep)];
        end

        function result = regionImage(image, labels, label)
            % One region at full intensity, the rest of the image dimmed.
            result = double(image);
            result(labels ~= label) = 0.15*result(labels ~= label);
        end

        function [edges, lines] = houghLines(image, sigma, peakCount)
            % point1 and point2 are [x y] in pixel coordinates and may lie outside the image.
            edges = edge(image,'canny',[],sigma);
            lines = struct('point1',{},'point2',{});
            if ~any(edges(:)), return; end
            [H,T,R] = hough(edges,'RhoResolution',1,'Theta',-90:0.25:89.75);
            neighbourhood = min([19 81], 2*floor((size(H)-1)/2)+1);
            P = houghpeaks(H,peakCount,'Threshold',0.5*max(H(:)),'NHoodSize',neighbourhood);
            for k = 1:size(P,1)
                rho = R(P(k,1)); theta = T(P(k,2));
                centre = [cosd(theta), sind(theta)]*rho + 1;
                offset = [-sind(theta), cosd(theta)]*sum(size(image));
                lines(k).point1 = centre - offset; lines(k).point2 = centre + offset;
            end
        end

        function [edges, circles] = houghCircles(image, rmin, rmax, peakCount)
            % Accumulator method of skimage.transform.hough_circle; circles holds [x y radius] rows.
            scale = min(1, 256/max(size(image)));
            if scale < 1, image = imresize(image,scale,'bilinear','Antialiasing',false); end
            edges = edge(image,'canny',[],1);
            found = zeros(0,4);
            for radius = max(3,floor(rmin*scale)):max(4,floor(rmax*scale)+1)-1
                theta = linspace(0,2*pi,ceil(8*radius)+1);
                offsets = unique(round(radius*[sin(theta.'), cos(theta.')]),'rows');
                ring = zeros(2*radius+1);
                ring(sub2ind(size(ring),offsets(:,1)+radius+1,offsets(:,2)+radius+1)) = 1/size(offsets,1);
                votes = conv2(double(edges),ring,'full');
                votes = votes(radius+(1:size(edges,1)), radius+(1:size(edges,2)));
                % The tolerance stops FFT or summation round-off from creating peaks.
                peaks = votes > max(0.5*max(votes(:)),1e-9) & votes >= imdilate(votes,ones(3))-1e-12;
                [row,column] = find(peaks);
                found = [found; column, row, repmat(radius,numel(row),1), votes(peaks)]; %#ok<AGROW>
            end
            [~,order] = sort(found(:,4),'descend');
            chosen = zeros(0,3);
            for k = order.'
                if size(chosen,1) >= peakCount, break; end
                % Skip centres touching one already taken at the same radius.
                if ~any(all(abs(chosen - found(k,1:3)) <= [1 1 0], 2))
                    chosen(end+1,:) = found(k,1:3); %#ok<AGROW>
                end
            end
            circles = [(chosen(:,1:2)-1)/scale+1, chosen(:,3)/scale];
        end

        function kernel = convolutionKernel(kind, width)
            if width < 1 || mod(width,2) ~= 1
                error('Kernel width must be a positive odd integer.');
            end
            offsets = (0:width-1).' - floor(width/2);
            if strcmp(kind,'Gaussian')
                kernel = exp(-(offsets.^2)/(2*(width/6)^2));
            else
                kernel = ones(width,1);
            end
            kernel = kernel/sum(kernel);
        end

        function placed = placeKernel(kernel, position, count)
            % Centre a kernel at a zero-based position on a periodic axis.
            if numel(kernel) > count, error('Kernel cannot be longer than the signal.'); end
            placed = zeros(count,1);
            placed(mod(position + (0:numel(kernel)-1) - floor(numel(kernel)/2), count) + 1) = kernel;
        end

        function output = periodicConvolve(values, kernel)
            output = imfilter(double(values(:)), kernel(:), 'conv', 'circular');
        end

        function [time, components, total, frequencies, amplitudes] = signalValues(waves, sweepFrequency)
            % waves holds one [frequency amplitude phase] row per sine wave.
            count = 512;
            time = (0:count-1).'/count;
            if nargin > 1, waves(1,1) = sweepFrequency; end
            components = sin(2*pi*time*waves(:,1).' + waves(:,3).').*waves(:,2).';
            total = sum(components,2);
            spectrum = abs(fft(total));
            frequencies = (0:count/2).';
            amplitudes = 2*spectrum(1:count/2+1)/count;
            amplitudes([1 end]) = amplitudes([1 end])/2;
        end

        function waves = nyquistFilter(waves, samplingRate)
            % Ideal anti-aliasing: silence waves at or above half the sampling rate.
            waves(waves(:,1) >= samplingRate/2, 2) = 0;
        end

        function frequency = aliasFrequency(frequency, samplingRate)
            frequency = abs(frequency - samplingRate*round(frequency/samplingRate));
        end

        function [sampleTimes, samples, reconstructed] = sampleAndReconstruct(waves, samplingRate, count)
            % Sample over one interval, then band-limited (periodic sinc) interpolation.
            sampleTimes = (0:samplingRate-1).'/samplingRate;
            samples = sum(sin(2*pi*sampleTimes*waves(:,1).' + waves(:,3).').*waves(:,2).', 2);
            reconstructed = interpft(samples,count);
        end
    end
end
