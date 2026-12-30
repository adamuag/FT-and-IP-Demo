function tests = testImageProcessing
    tests = functiontests(localfunctions);
end

function testNormalization(testCase)
    x=uint8([0 127;255 64]); y=ImageProcessingFunctions.normalize01(x);
    verifyEqual(testCase,y,[0 127/255;1 64/255],'AbsTol',1e-12);
end

function testFourierMask(testCase)
    [mask,D]=ImageProcessingFunctions.frequencyMask([64 64],'Low-pass','Ideal',10,5);
    verifySize(testCase,mask,[64 64]); verifyTrue(testCase,all(mask(:)<=1)); verifyTrue(testCase,max(D(:))>10);
end

function testConvolution(testCase)
    image=rand(31,29); [spatial,frequency]=ImageProcessingFunctions.compareConvolution(image,'Smooth',3);
    verifySize(testCase,spatial,size(image)); verifySize(testCase,frequency,size(image)); verifyLessThan(testCase,max(abs(spatial-frequency),[],'all'),1e-12);
end

function testNoise(testCase)
    image=repmat(0.5,12,12);
    for type=["Gaussian","Salt & pepper","Speckle","None"]
        noisy=ImageProcessingFunctions.addNoise(image,char(type),0.1,0.1,42);
        verifySize(testCase,noisy,size(image)); verifyTrue(testCase,all(noisy(:)>=0 & noisy(:)<=1));
    end
end

function testEdgesAndTransforms(testCase)
    image=checkerboard(8);
    sobel=ImageProcessingFunctions.detectEdges(image,'Sobel',1); canny=ImageProcessingFunctions.detectEdges(image,'Canny',1);
    verifySize(testCase,sobel,size(image)); verifySize(testCase,canny,size(image));
    flipped=ImageProcessingFunctions.geometricTransform(image,'Mirror horizontally',0,1,0,0);
    verifyEqual(testCase,flipped,fliplr(image));
end

function testSegmentation(testCase)
    image=zeros(64,64); image(16:48,16:48)=1;
    [mask,cutoff]=ImageProcessingFunctions.thresholdSegment(image,0.5,'Manual');
    verifyEqual(testCase,sum(mask(:)),33^2); verifyEqual(testCase,cutoff,0.5);
    contours=ImageProcessingFunctions.findContours(mask); verifyNotEmpty(testCase,contours);
end
