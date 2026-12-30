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

        function x = toGrayscale(x)
            x = double(x);
            if ndims(x) == 3 && size(x,3) >= 3
                x = rgb2gray(ImageProcessingFunctions.normalize01(x(:,:,1:3)));
            else
                x = squeeze(x);
                x = double(x);
            end
        end

        function [mask, D] = frequencyMask(sz, type, shape, d0, width)
            [rows, cols] = deal(sz(1), sz(2));
            [Y, X] = ndgrid((-rows/2):(rows/2-1), (-cols/2):(cols/2-1));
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
            padded = zeros(size(image));
            center = (n+1)/2;
            padded(1:n,1:n) = kernel;
            padded = circshift(padded,[1-center,1-center]);
            frequency = real(ifft2(fft2(image).*fft2(padded)));
        end

        function noisy = addNoise(image, noiseType, amount, probability, seed)
            rng(seed,'twister'); image = ImageProcessingFunctions.normalize01(image);
            switch noiseType
                case 'Gaussian'
                    noisy = imnoise(image,'gaussian',0,amount^2);
                case 'Salt & pepper'
                    noisy = imnoise(image,'salt & pepper',probability);
                case 'Speckle'
                    noisy = imnoise(image,'speckle',amount);
                otherwise
                    noisy = image;
            end
            noisy = ImageProcessingFunctions.normalize01(noisy);
        end

        function result = denoiseImage(image, method, sigma, n)
            switch method
                case 'Gaussian'
                    result = imgaussfilt(image,sigma,'Padding','symmetric');
                case 'Median'
                    result = medfilt2(image,[n n],'symmetric');
                otherwise
                    result = imfilter(image,ones(n,n)/(n*n),'conv','symmetric');
            end
        end

        function result = blurImage(image, method, n, sigma)
            switch method
                case 'Gaussian'
                    result = imgaussfilt(image,sigma,'Padding','symmetric');
                case 'Median'
                    result = medfilt2(image,[n n],'symmetric');
                otherwise
                    result = imfilter(image,ones(n,n)/(n*n),'conv','symmetric');
            end
        end

        function result = detectEdges(image, method, sigma)
            switch method
                case 'Sobel'
                    Gx = imfilter(image,[-1 0 1;-2 0 2;-1 0 1]);
                    Gy = imfilter(image,[1 2 1;0 0 0;-1 -2 -1]);
                    result = sqrt(Gx.^2+Gy.^2);
                case 'Laplacian'
                    result = abs(imfilter(image,[0 1 0;1 -4 1;0 1 0],'conv','symmetric'));
                otherwise
                    result = edge(image,'canny',[],sigma);
            end
            result = ImageProcessingFunctions.normalize01(result);
        end

        function result = geometricTransform(image, operation, angle, scale, dx, dy)
            switch operation
                case 'Rotate'
                    result = imrotate(image,angle,'bicubic','crop');
                case 'Scale'
                    outputSize = round(size(image)*scale);
                    result = imresize(image,outputSize,'bicubic');
                    if scale <= 1
                        canvas = zeros(size(image));
                        r = floor((size(image)-size(result))/2)+1;
                        rrange = r(1):(r(1)+size(result,1)-1);
                        crange = r(2):(r(2)+size(result,2)-1);
                        canvas(rrange,crange) = result;
                        result = canvas;
                    else
                        crop = floor((size(result)-size(image))/2)+1;
                        result = result(crop(1):(crop(1)+size(image,1)-1),crop(2):(crop(2)+size(image,2)-1));
                    end
                case 'Mirror horizontally'
                    result = fliplr(image);
                case 'Mirror vertically'
                    result = flipud(image);
                otherwise
                    result = imtranslate(image,[dx,dy],'FillValues',0);
            end
            result = ImageProcessingFunctions.normalize01(result);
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
            B = bwboundaries(mask,'noholes');
            contours = B;
        end

        function [edges, lines] = houghLines(image, sigma, peakCount)
            edges = edge(image,'canny',[],sigma);
            [H,T,R] = hough(edges,'RhoResolution',1,'Theta',-90:89);
            P = houghpeaks(H,peakCount,'threshold',0.5*max(H(:)));
            lines = struct('point1',{},'point2',{});
            for k = 1:size(P,1)
                rho = R(P(k,1)); theta = T(P(k,2))*pi/180;
                x1 = 1; y1 = (rho-x1*cos(theta))/sin(theta);
                x2 = size(image,2); y2 = (rho-x2*cos(theta))/sin(theta);
                lines(k).point1 = [x1,y1]; lines(k).point2 = [x2,y2];
            end
        end

        function [edges, circles] = houghCircles(image, rmin, rmax, peakCount)
            edges = edge(image,'canny');
            [centers,radii,metric] = imfindcircles(edges,[rmin,rmax],'ObjectPolarity','bright','Sensitivity',0.85,'Method','PhaseCode');
            if ~isempty(radii)
                count = min(peakCount,numel(radii));
                [~,order] = sort(metric,'descend');
                centers = centers(order(1:count),:); radii = radii(order(1:count));
                circles = [centers,radii];
            else
                circles = zeros(0,3);
            end
        end
    end
end
