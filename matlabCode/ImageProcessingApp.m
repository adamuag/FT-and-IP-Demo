classdef ImageProcessingApp < matlab.apps.AppBase
    properties (Access=public)
        UIFigure matlab.ui.Figure
        Nav matlab.ui.control.ListBox
        UploadButton matlab.ui.control.Button
        GrayscaleSwitch matlab.ui.control.Switch
        FrameSlider matlab.ui.control.Slider
        SliceSlider matlab.ui.control.Slider
        InfoLabel matlab.ui.control.Label
        MainPanel matlab.ui.container.Panel
        Data
        ImageName char = 'Synthetic sample'
        Preview
        Active
        Timer
    end

    methods (Access=public)
        function app = ImageProcessingApp
            app.createComponents();
            app.loadDefault();
            app.updateNavigation();
            app.UIFigure.Visible='on';
        end

        function delete(app)
            if isa(app.Timer,'timer') && isvalid(app.Timer), stop(app.Timer); delete(app.Timer); end
            delete(app.UIFigure);
        end
    end

    methods (Access=private)
        function createComponents(app)
            app.UIFigure=uifigure('Name','MATLAB Image Processing Lab','Position',[100 100 1180 760]);
            app.UIFigure.CloseRequestFcn=@(~,~) delete(app);
            grid=uigridlayout(app.UIFigure,[1 2]); grid.ColumnWidth={220,'1x'}; grid.Padding=[8 8 8 8];
            sidebar=uipanel(grid,'Title','Navigation','Scrollable','on'); sidebar.Layout.Row=1; sidebar.Layout.Column=1;
            sgrid=uigridlayout(sidebar,[11 1]); sgrid.RowHeight={'fit','fit','fit','fit','fit','fit','fit','fit','fit','fit','1x'};
            app.Nav=uilistbox(sgrid,'Items',{'Fourier filtering','Fourier intuition','Intensity & filtering','Segmentation','Documentation'},'Value','Fourier filtering');
            app.Nav.ValueChangedFcn=@(~,~) app.updateNavigation(); app.Nav.Layout.Row=1;
            app.UploadButton=uibutton(sgrid,'Text','Upload image or array');
            app.UploadButton.ButtonPushedFcn=@(~,~) app.uploadImage();
            app.UploadButton.Layout.Row=2;
            app.InfoLabel=uilabel(sgrid,'Text',''); app.InfoLabel.Layout.Row=3;
            uilabel(sgrid,'Text','Display 3D/4D slices');
            app.FrameSlider=uislider(sgrid,'Limits',[1 2],'Value',1,'Visible','off');
            app.FrameSlider.ValueChangedFcn=@(~,~) app.refreshActive();
            app.FrameSlider.Layout.Row=5;
            app.SliceSlider=uislider(sgrid,'Limits',[1 2],'Value',1,'Visible','off');
            app.SliceSlider.ValueChangedFcn=@(~,~) app.refreshActive();
            app.SliceSlider.Layout.Row=6;
            uilabel(sgrid,'Text','RGB as grayscale');
            app.GrayscaleSwitch=uiswitch(sgrid,'Items',{'Off','On'},'Value','Off');
            app.GrayscaleSwitch.ValueChangedFcn=@(~,~) app.refreshActive();
            app.GrayscaleSwitch.Layout.Row=8;
            app.MainPanel=uipanel(grid,'BorderType','none'); app.MainPanel.Layout.Row=1; app.MainPanel.Layout.Column=2;
        end

        function loadDefault(app)
            candidates={fullfile(matlabroot,'toolbox','images','imdata','cameraman.tif'),fullfile(matlabroot,'toolbox','images','imdata','rice.png')};
            app.Data=[];
            for k=1:numel(candidates)
                if exist(candidates{k},'file')
                    app.Data=imread(candidates{k}); app.ImageName=candidates{k}; break;
                end
            end
            if isempty(app.Data)
                [X,Y]=meshgrid(linspace(-1,1,512)); app.Data=uint8(255*(0.5+0.5*sin(8*pi*X).*cos(6*pi*Y)));
            end
            app.refreshActive();
        end

        function uploadImage(app)
            [file,path]=uigetfile({'*.png;*.jpg;*.jpeg;*.tif;*.bmp','Images';'*.mat','MAT workspace';'*.npy','NumPy array'},'Select image or array');
            if isequal(file,0), return; end
            try
                [~,~,ext]=fileparts(file); ext=lower(ext);
                if strcmp(ext,'.npy')
                    data=readNPY(fullfile(path,file));
                elseif strcmp(ext,'.mat')
                    s=load(fullfile(path,file)); names=fieldnames(s); data=s.(names{1});
                else
                    data=imread(fullfile(path,file));
                end
                app.Data=data; app.ImageName=file; app.refreshActive();
            catch err
                uialert(app.UIFigure,err.message,'Image load error');
            end
        end

        function refreshActive(app)
            if isempty(app.Data), return; end
            x=app.Data;
            if ndims(x)==4
                app.FrameSlider.Visible='on'; app.FrameSlider.Limits=[1,max(2,size(x,1))]; app.SliceSlider.Visible='on'; app.SliceSlider.Limits=[1,max(2,size(x,2))];
                f=min(max(round(app.FrameSlider.Value),1),size(x,1)); z=min(max(round(app.SliceSlider.Value),1),size(x,2)); x=x(f,z,:,:); x=squeeze(x);
            elseif ndims(x)==3 && size(x,3)~=3 && size(x,3)~=4
                app.FrameSlider.Visible='off'; app.SliceSlider.Visible='on'; app.SliceSlider.Limits=[1,max(2,size(x,1))]; z=min(max(round(app.SliceSlider.Value),1),size(x,1)); x=x(z,:,:); x=squeeze(x);
            else
                app.FrameSlider.Visible='off'; app.SliceSlider.Visible='off';
            end
            app.Preview=x;
            if strcmp(app.GrayscaleSwitch.Value,'On') || (ndims(x)==3 && size(x,3)>=3)
                app.Active=ImageProcessingFunctions.normalize01(ImageProcessingFunctions.toGrayscale(x));
            else
                app.Active=ImageProcessingFunctions.normalize01(x);
            end
            mn=min(app.Data(:)); mx=max(app.Data(:));
            app.InfoLabel.Text=sprintf('File: %s\nShape: %s\nType: %s\nRange: %.4g to %.4g',app.ImageName,mat2str(size(app.Data)),class(app.Data),mn,mx);
            app.updateNavigation();
        end

        function updateNavigation(app)
            delete(app.MainPanel.Children);
            switch app.Nav.Value
                case 'Fourier filtering', app.buildFourier();
                case 'Fourier intuition', app.buildFourierIntuition();
                case 'Intensity & filtering', app.buildIntensity();
                case 'Segmentation', app.buildSegmentation();
                otherwise, app.buildDocumentation();
            end
        end

        function buildFourier(app)
            panel=uipanel(app.MainPanel,'Title','Fourier filtering','BorderType','none'); panel.Position=[1 1 app.MainPanel.Position(3:4)];
            g=uigridlayout(panel,[2 4]); g.RowHeight={'fit','1x'}; g.ColumnWidth={'1x','1x','1x','1x'};
            dd1=uidropdown(g,'Items',{'Low-pass','High-pass','Band-pass'},'Value','Low-pass'); dd1.Layout.Row=1; dd1.Layout.Column=1;
            dd2=uidropdown(g,'Items',{'Ideal','Gaussian'},'Value','Ideal'); dd2.Layout.Row=1; dd2.Layout.Column=2;
            s1=uislider(g,'Limits',[1,round(min(size(app.Active))/2)],'Value',30); s1.Layout.Row=1; s1.Layout.Column=3;
            s2=uislider(g,'Limits',[1,round(min(size(app.Active))/2)],'Value',20); s2.Layout.Row=1; s2.Layout.Column=4;
            dd1.ValueChangedFcn=@(~,~) app.drawFourier(g); dd2.ValueChangedFcn=@(~,~) app.drawFourier(g);
            s1.ValueChangedFcn=@(~,~) app.drawFourier(g); s2.ValueChangedFcn=@(~,~) app.drawFourier(g);
            app.drawFourier(g);
        end

        function drawFourier(app,g)
            dd=g.Children(find(isa(g.Children,'matlab.ui.control.DropDown'),1)); %#ok<FNDSB>
            drops=findobj(g,'Type','uidropdown'); drops=drops(end:-1:1);
            sliders=findobj(g,'Type','uislider'); sliders=sliders(end:-1:1);
            type=drops(1).Value; shape=drops(2).Value; d0=sliders(1).Value; width=sliders(2).Value;
            [mask,D]=ImageProcessingFunctions.frequencyMask(size(app.Active),type,shape,d0,width); %#ok<ASGLU>
            [spectrum,masked,filtered]=ImageProcessingFunctions.fftFilter(app.Active,mask);
            old=findobj(g,'Type','matlab.graphics.axis.Axes'); delete(old);
            ax1=uiaxes(g); ax1.Layout.Row=2; ax1.Layout.Column=1; imagesc(ax1,app.Preview); axis(ax1,'image'); title(ax1,'Original spatial image'); colorbar(ax1);
            ax2=uiaxes(g); ax2.Layout.Row=2; ax2.Layout.Column=2; imagesc(ax2,20*log10(abs(spectrum)+1)); axis(ax2,'image'); title(ax2,'Log-magnitude spectrum'); colorbar(ax2);
            ax3=uiaxes(g); ax3.Layout.Row=2; ax3.Layout.Column=3; imagesc(ax3,filtered); axis(ax3,'image'); title(ax3,'Filtered spatial image'); colorbar(ax3);
            ax4=uiaxes(g); ax4.Layout.Row=2; ax4.Layout.Column=4; imagesc(ax4,mask.*20*log10(abs(masked)+1)); axis(ax4,'image'); title(ax4,'Filter mask / masked spectrum'); colorbar(ax4);
        end

        function buildFourierIntuition(app)
            panel=uipanel(app.MainPanel,'Title','Fourier intuition','BorderType','none'); panel.Position=[1 1 app.MainPanel.Position(3:4)];
            g=uigridlayout(panel,[2 4]); g.RowHeight={'fit','1x'};
            freq=[3 8 15]; amp=[1,.6,.35]; phase=zeros(1,3);
            for k=1:3
                q=uipanel(g,'Title',sprintf('Wave %d',k)); q.Layout.Row=1; q.Layout.Column=k;
                qg=uigridlayout(q,[3 1]); qg.RowHeight={'fit','fit','fit'};
                uilabel(qg,'Text','Frequency'); sf=uislider(qg,'Limits',[1 30],'Value',freq(k)); sf.Layout.Row=1;
                uilabel(qg,'Text','Amplitude'); sa=uislider(qg,'Limits',[0 2],'Value',amp(k)); sa.Layout.Row=2;
                uilabel(qg,'Text','Phase'); sp=uislider(qg,'Limits',[-pi pi],'Value',0); sp.Layout.Row=3;
            end
            controls=uipanel(g,'Title','Animation'); controls.Layout.Row=1; controls.Layout.Column=4;
            cg=uigridlayout(controls,[2 1]); playButton=uibutton(cg,'Text','Play sweep'); pauseButton=uibutton(cg,'Text','Pause');
            playButton.ButtonPushedFcn=@(~,~) app.startWaveSweep(g); pauseButton.ButtonPushedFcn=@(~,~) app.stopWaveSweep();
            ax1=uiaxes(g); ax1.Layout.Row=2; ax1.Layout.Column=[1 3]; title(ax1,'Combined waveform'); xlabel(ax1,'Time'); ylabel(ax1,'Amplitude');
            ax2=uiaxes(g); ax2.Layout.Row=2; ax2.Layout.Column=4; title(ax2,'FFT amplitude'); xlabel(ax2,'Frequency'); ylabel(ax2,'Amplitude');
            app.drawWaves(g);
            waveSliders=findobj(g,'Type','uislider');
            for k=1:numel(waveSliders)
                waveSliders(k).ValueChangedFcn=@(~,~) app.drawWaves(g);
            end
        end

        function vals=getWaves(app,g)
            sliders=findobj(g,'Type','uislider'); sliders=sliders(end:-1:1); vals=zeros(3,3);
            for k=1:3
                vals(k,:)=[sliders(3*k-2).Value,sliders(3*k-1).Value,sliders(3*k).Value];
            end
        end

        function drawWaves(app,g,sweep)
            if nargin<3, sweep=[]; end
            vals=app.getWaves(g); t=(0:511)'/512;
            components=zeros(512,3);
            for k=1:3
                f=vals(k,1); if k==1 && ~isempty(sweep), f=sweep; end
                components(:,k)=vals(k,2)*sin(2*pi*f*t+vals(k,3));
            end
            combined=sum(components,2);
            F=abs(fft(combined)); freq=(0:255)'*2; amp=2*F(1:256)/512;
            ax=findobj(g,'Type','matlab.graphics.axis.Axes'); if numel(ax)<2, return; end
            ax=sort(ax,'ComparisonMethod','location','ComparisonOrder','xy');
            cla(ax(1)); plot(ax(1),t,components(:,1),t,components(:,2),t,components(:,3),t,combined,'LineWidth',1.5); legend(ax(1),'Wave 1','Wave 2','Wave 3','Sum','Location','northoutside'); xlabel(ax(1),'Time'); ylabel(ax(1),'Amplitude'); title(ax(1),'Spatial / time-domain signal');
            cla(ax(2)); bar(ax(2),freq,amp); xlabel(ax(2),'Frequency'); ylabel(ax(2),'Amplitude'); title(ax(2),'FFT amplitude'); xlim(ax(2),[0,32]);
        end

        function startWaveSweep(app,g)
            app.stopWaveSweep(); app.Timer=timer('ExecutionMode','fixedRate','Period',0.12,'TimerFcn',@(~,~) app.timerSweep(g)); app.Timer.UserData=1; start(app.Timer);
        end
        function timerSweep(app,g)
            k=app.Timer.UserData; app.drawWaves(g,k); k=k+1; if k>30, k=1; end; app.Timer.UserData=k;
        end
        function stopWaveSweep(app)
            if isa(app.Timer,'timer') && isvalid(app.Timer), stop(app.Timer); delete(app.Timer); app.Timer=[]; end
        end

        function buildIntensity(app)
            panel=uipanel(app.MainPanel,'Title','Intensity & filtering','BorderType','none'); panel.Position=[1 1 app.MainPanel.Position(3:4)];
            tg=uitabgroup(panel,'Position',[1 1 panel.Position(3:4)]);
            tgTabs={'Gamma correction','Thresholding','Spatial vs frequency','Image operations'};
            tabs=arrayfun(@(n) uitab(tg,'Title',tgTabs{n}),1:4,'UniformOutput',false);
            app.buildGamma(tabs{1}); app.buildThreshold(tabs{2}); app.buildCompare(tabs{3}); app.buildOperations(tabs{4});
        end

        function buildGamma(app,tab)
            g=uigridlayout(tab,[1 3]); g.ColumnWidth={180,'1x','1x'};
            s=uislider(g,'Limits',[0.1 5],'Value',1); s.Layout.Row=1; s.Layout.Column=1;
            s.ValueChangedFcn=@(~,~) app.drawGamma(g,s.Value);
            app.drawGamma(g,s.Value);
        end
        function drawGamma(app,g,gamma)
            old=findobj(g,'Type','matlab.graphics.axis.Axes'); delete(old);
            x=(0:255)'/255;
            ax1=uiaxes(g); ax1.Layout.Row=1; ax1.Layout.Column=2;
            plot(ax1,x,x.^gamma,'LineWidth',2); xlabel(ax1,'Input'); ylabel(ax1,'Output'); title(ax1,'Transfer curve');
            ax2=uiaxes(g); ax2.Layout.Row=1; ax2.Layout.Column=3;
            imagesc(ax2,app.Active.^gamma); axis(ax2,'image'); title(ax2,'Gamma-corrected image'); colorbar(ax2);
        end

        function buildThreshold(app,tab)
            g=uigridlayout(tab,[1 3]); g.ColumnWidth={200,'1x','1x'};
            dd=uidropdown(g,'Items',{'Manual','Otsu'},'Value','Manual'); dd.Layout.Row=1; dd.Layout.Column=1;
            s=uislider(g,'Limits',[0 1],'Value',0.5); s.Layout.Row=1; s.Layout.Column=1;
            dd.ValueChangedFcn=@(~,~) app.drawThreshold(g); s.ValueChangedFcn=@(~,~) app.drawThreshold(g);
            app.drawThreshold(g);
        end
        function drawThreshold(app,g)
            dd=findobj(g,'Type','uidropdown'); s=findobj(g,'Type','uislider');
            if strcmp(dd.Value,'Otsu'), t=graythresh(app.Active); else, t=s.Value; end
            old=findobj(g,'Type','matlab.graphics.axis.Axes'); delete(old);
            ax1=uiaxes(g); ax1.Layout.Row=1; ax1.Layout.Column=2;
            histogram(ax1,app.Active(:),128); xline(ax1,t,'r','Threshold','LineWidth',2); title(ax1,'Intensity histogram'); xlabel(ax1,'Intensity'); ylabel(ax1,'Pixel count');
            ax2=uiaxes(g); ax2.Layout.Row=1; ax2.Layout.Column=3;
            imagesc(ax2,app.Active>t); axis(ax2,'image'); title(ax2,sprintf('Thresholded image (T=%.3f)',t)); colorbar(ax2,'Ticks',[0 1]);
        end

        function buildCompare(app,tab)
            g=uigridlayout(tab,[1 5]); g.ColumnWidth={180,180,'1x','1x','1x'};
            op=uidropdown(g,'Items',{'Smooth','Sharpen'},'Value','Smooth'); op.Layout.Row=1; op.Layout.Column=1;
            sz=uidropdown(g,'Items',{'3','5','7','9'},'Value','3'); sz.Layout.Row=1; sz.Layout.Column=2;
            op.ValueChangedFcn=@(~,~) app.drawCompare(g); sz.ValueChangedFcn=@(~,~) app.drawCompare(g);
            app.drawCompare(g);
        end
        function drawCompare(app,g)
            drop=findobj(g,'Type','uidropdown'); op=drop(1).Value; sz=drop(2).Value;
            [spatial,frequency]=ImageProcessingFunctions.compareConvolution(app.Active,op,str2double(sz)); diff=abs(spatial-frequency);
            old=findobj(g,'Type','matlab.graphics.axis.Axes'); delete(old);
            ax1=uiaxes(g); ax1.Layout.Row=1; ax1.Layout.Column=3; imagesc(ax1,spatial); axis(ax1,'image'); title(ax1,'Spatial convolution'); colorbar(ax1);
            ax2=uiaxes(g); ax2.Layout.Row=1; ax2.Layout.Column=4; imagesc(ax2,frequency); axis(ax2,'image'); title(ax2,'Frequency multiplication'); colorbar(ax2);
            ax3=uiaxes(g); ax3.Layout.Row=1; ax3.Layout.Column=5; imagesc(ax3,diff); axis(ax3,'image'); title(ax3,'Pixel difference'); colorbar(ax3);
        end

        function buildOperations(app,tab)
            g=uigridlayout(tab,[2 4]); g.RowHeight={'fit','1x'};
            op=uidropdown(g,'Items',{'Denoising','Blurring','Edge detection','Geometric transform'},'Value','Denoising'); op.Layout.Row=1; op.Layout.Column=1;
            op.ValueChangedFcn=@(~,~) app.drawOperations(g);
            app.drawOperations(g);
        end
        function drawOperations(app,g)
            controls=findobj(g,'Type','uidropdown'); operationControls=[];
            for k=1:numel(controls)
                if controls(k).Parent==g, operationControls=controls(k); break; end
            end
            operation=operationControls.Value;
            for k=numel(g.Children):-1:1
                child=g.Children(k);
                if child~=operationControls, delete(child); end
            end
            oldAxes=findobj(g,'Type','matlab.graphics.axis.Axes'); delete(oldAxes);
            sizeDrop=[]; sigmaSlider=[]; edgeMethod=[]; angleSlider=[]; scaleSlider=[]; transformDrop=[];
            if strcmp(operation,'Denoising')
                method=uidropdown(g,'Items',{'Gaussian','Median','Mean'},'Value','Gaussian'); method.Layout.Row=1; method.Layout.Column=2;
                sigmaSlider=uislider(g,'Limits',[0.1 5],'Value',1); sigmaSlider.Layout.Row=1; sigmaSlider.Layout.Column=3;
                sizeDrop=uidropdown(g,'Items',{'3','5','7','9'},'Value','3'); sizeDrop.Layout.Row=1; sizeDrop.Layout.Column=4;
                method.ValueChangedFcn=@(~,~) app.drawOperationResult(g,operation,method,sigmaSlider,sizeDrop,[]); sigmaSlider.ValueChangedFcn=@(~,~) app.drawOperationResult(g,operation,method,sigmaSlider,sizeDrop,[]); sizeDrop.ValueChangedFcn=@(~,~) app.drawOperationResult(g,operation,method,sigmaSlider,sizeDrop,[]);
                app.drawOperationResult(g,operation,method,sigmaSlider,sizeDrop,[]);
            elseif strcmp(operation,'Blurring')
                method=uidropdown(g,'Items',{'Gaussian','Mean','Median'},'Value','Gaussian'); method.Layout.Row=1; method.Layout.Column=2;
                sigmaSlider=uislider(g,'Limits',[0.1 5],'Value',1); sigmaSlider.Layout.Row=1; sigmaSlider.Layout.Column=3;
                sizeDrop=uidropdown(g,'Items',{'3','5','7','9'},'Value','5'); sizeDrop.Layout.Row=1; sizeDrop.Layout.Column=4;
                method.ValueChangedFcn=@(~,~) app.drawOperationResult(g,operation,method,sigmaSlider,sizeDrop,[]); sigmaSlider.ValueChangedFcn=@(~,~) app.drawOperationResult(g,operation,method,sigmaSlider,sizeDrop,[]); sizeDrop.ValueChangedFcn=@(~,~) app.drawOperationResult(g,operation,method,sigmaSlider,sizeDrop,[]);
                app.drawOperationResult(g,operation,method,sigmaSlider,sizeDrop,[]);
            elseif strcmp(operation,'Edge detection')
                edgeMethod=uidropdown(g,'Items',{'Sobel','Laplacian','Canny'},'Value','Sobel'); edgeMethod.Layout.Row=1; edgeMethod.Layout.Column=2;
                sigmaSlider=uislider(g,'Limits',[0.5 3],'Value',1); sigmaSlider.Layout.Row=1; sigmaSlider.Layout.Column=3;
                edgeMethod.ValueChangedFcn=@(~,~) app.drawOperationResult(g,operation,edgeMethod,sigmaSlider,[],[]); sigmaSlider.ValueChangedFcn=@(~,~) app.drawOperationResult(g,operation,edgeMethod,sigmaSlider,[],[]);
                app.drawOperationResult(g,operation,edgeMethod,sigmaSlider,[],[]);
            else
                transformDrop=uidropdown(g,'Items',{'Rotate','Scale','Mirror horizontally','Mirror vertically','Translate'},'Value','Rotate'); transformDrop.Layout.Row=1; transformDrop.Layout.Column=2;
                angleSlider=uislider(g,'Limits',[-180 180],'Value',0); angleSlider.Layout.Row=1; angleSlider.Layout.Column=3;
                scaleSlider=uislider(g,'Limits',[0.1 2],'Value',1); scaleSlider.Layout.Row=1; scaleSlider.Layout.Column=4;
                transformDrop.ValueChangedFcn=@(~,~) app.drawOperationResult(g,operation,transformDrop,angleSlider,scaleSlider,[]); angleSlider.ValueChangedFcn=@(~,~) app.drawOperationResult(g,operation,transformDrop,angleSlider,scaleSlider,[]); scaleSlider.ValueChangedFcn=@(~,~) app.drawOperationResult(g,operation,transformDrop,angleSlider,scaleSlider,[]);
                app.drawOperationResult(g,operation,transformDrop,angleSlider,scaleSlider,[]);
            end
        end

        function drawOperationResult(app,g,operation,controlA,controlB,controlC)
            old=findobj(g,'Type','matlab.graphics.axis.Axes'); delete(old);
            switch operation
                case 'Denoising'
                    result=ImageProcessingFunctions.denoiseImage(app.Active,controlA.Value,controlB.Value,str2double(controlC.Value));
                    titleText='Denoising result';
                case 'Blurring'
                    result=ImageProcessingFunctions.blurImage(app.Active,controlA.Value,str2double(controlC.Value),controlB.Value); titleText='Blurring result';
                case 'Edge detection'
                    result=ImageProcessingFunctions.detectEdges(app.Active,controlA.Value,controlB.Value); titleText='Edge result';
                otherwise
                    transform=controlA.Value; angle=controlB.Value; scale=controlC.Value; result=ImageProcessingFunctions.geometricTransform(app.Active,transform,angle,scale,0,0); titleText=strcat(transform,' result');
            end
            ax1=uiaxes(g); ax1.Layout.Row=2; ax1.Layout.Column=[1 2]; imagesc(ax1,app.Active); axis(ax1,'image'); title(ax1,'Original'); colorbar(ax1);
            ax2=uiaxes(g); ax2.Layout.Row=2; ax2.Layout.Column=[3 4]; imagesc(ax2,result); axis(ax2,'image'); title(ax2,titleText); colorbar(ax2);
        end

        function buildSegmentation(app)
            panel=uipanel(app.MainPanel,'Title','Segmentation','BorderType','none'); panel.Position=[1 1 app.MainPanel.Position(3:4)];
            g=uigridlayout(panel,[2 3]); g.RowHeight={'fit','1x'};
            dd=uidropdown(g,'Items',{'Threshold','Contours','Hough transform'},'Value','Threshold'); dd.Layout.Row=1; dd.Layout.Column=1;
            dd.ValueChangedFcn=@(~,~) app.drawSegmentation(g);
            app.drawSegmentation(g);
        end

        function drawSegmentation(app,g)
            controls=findobj(g,'Type','uidropdown'); methodDrop=[];
            for k=1:numel(controls)
                if controls(k).Parent==g, methodDrop=controls(k); break; end
            end
            method=methodDrop.Value;
            for k=numel(g.Children):-1:1
                child=g.Children(k);
                if child~=methodDrop && ~isa(child,'matlab.graphics.axis.Axes'), delete(child); end
            end
            old=findobj(g,'Type','matlab.graphics.axis.Axes'); delete(old);
            ax=uiaxes(g); ax.Layout.Row=2; ax.Layout.Column=[1 3]; imagesc(ax,app.Active); axis(ax,'image'); hold(ax,'on'); title(ax,method);
            if strcmp(method,'Threshold')
                [mask,cutoff]=ImageProcessingFunctions.thresholdSegment(app.Active,0.5,'Otsu');
                maskOverlay=cat(3,app.Active,app.Active,app.Active); maskOverlay(:,:,1)=maskOverlay(:,:,1)+0.7*mask;
                imagesc(ax,maskOverlay); hold(ax,'off'); title(ax,sprintf('Otsu threshold %.3f',cutoff));
            elseif strcmp(method,'Contours')
                [mask,~]=ImageProcessingFunctions.thresholdSegment(app.Active,0.5,'Otsu'); contours=ImageProcessingFunctions.findContours(mask);
                for k=1:numel(contours), plot(ax,contours{k}(:,2),contours{k}(:,1),'r','LineWidth',1.5); end
                title(ax,'Original image with detected contours'); hold(ax,'off');
            else
                feature=uidropdown(g,'Items',{'Lines','Circles'},'Value','Lines'); feature.Layout.Row=1; feature.Layout.Column=2;
                feature.ValueChangedFcn=@(~,~) app.drawSegmentationResult(g,ax,feature);
                app.drawSegmentationResult(g,ax,feature);
            end
        end

        function drawSegmentationResult(app,g,ax,feature)
            delete(findobj(ax,'Type','line'));
            if strcmp(feature.Value,'Lines')
                [~,lines]=ImageProcessingFunctions.houghLines(app.Active,1,8);
                for k=1:numel(lines)
                    p1=lines(k).point1; p2=lines(k).point2;
                    plot(ax,[p1(1),p2(1)],[p1(2),p2(2)],'r','LineWidth',1.5);
                end
                title(ax,'Original image with Hough lines');
            else
                [~,circles]=ImageProcessingFunctions.houghCircles(app.Active,5,50,6);
                for k=1:size(circles,1)
                    cx=circles(k,1); cy=circles(k,2); radius=circles(k,3); theta=linspace(0,2*pi,120);
                    plot(ax,cx+radius*cos(theta),cy+radius*sin(theta),'r','LineWidth',1.5);
                end
                title(ax,'Original image with Hough circles');
            end
        end

        function buildDocumentation(app)
            panel=uipanel(app.MainPanel,'Title','Technical documentation','BorderType','none'); panel.Position=[1 1 app.MainPanel.Position(3:4)];
            text=uieditfield(panel,'text','Editable','off','Multiline','on','Position',[10 10 panel.Position(3)-20 panel.Position(4)-20]);
            text.Value={ 'Image loading: normalize I_n=(I-Imin)/(Imax-Imin).' 'Fourier: F=fftshift(fft2(I)); Fm=F.*mask; ifft2(ifftshift(Fm)).' 'Gamma: Iout=Iin.^gamma.' 'Otsu: minimize weighted within-class variance.' 'Convolution: g*K=sum K(i,j)g(x-i,y-j).' 'Gaussian blur: G=e^(-(x^2+y^2)/(2sigma^2)).' 'Sobel: sqrt(Gx^2+Gy^2). Laplacian: Ixx+Iyy. Canny: smoothing, gradient, suppression, hysteresis.' 'Segmentation: mask=I>=T; find_contours(mask).' 'Hough line: rho=x cos(theta)+y sin(theta). Hough circle: (x-a)^2+(y-b)^2=r^2.'};
        end
    end
end
