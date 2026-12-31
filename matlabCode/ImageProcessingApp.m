classdef ImageProcessingApp < matlab.apps.AppBase
    % MATLAB version of the Streamlit Image Processing Lab (without its documentation page).

    properties (Access=public)
        UIFigure matlab.ui.Figure
        Nav matlab.ui.control.ListBox
    end

    properties (Access=private)
        Data
        ImageName char = 'Sample: camera'
        Preview
        Active
        Timer
        Side struct = struct()
        Page
    end

    methods (Access=public)
        function app = ImageProcessingApp
            app.createComponents();
            app.loadDefault();
            app.UIFigure.Visible='on';
        end

        function delete(app)
            app.stopAnimation();
            if ~isempty(app.UIFigure) && isvalid(app.UIFigure), delete(app.UIFigure); end
        end

        function openFile(app,file)  % no-test-required: covered by the app UI test
            data=ImageProcessingFunctions.loadImage(file);
            [~,name,ext]=fileparts(file);
            app.setImage(data,[name ext]);
        end
    end

    methods (Access=private)
        %% Window, sidebar and image selection
        function createComponents(app)  % no-test-required: UI only
            app.UIFigure=uifigure('Name','MATLAB Image Processing Lab','Position',[80 60 1280 800],'Visible','off');
            app.UIFigure.CloseRequestFcn=@(~,~) delete(app);
            grid=uigridlayout(app.UIFigure,[1 2]); grid.ColumnWidth={230,'1x'}; grid.RowHeight={'1x'};
            side=uigridlayout(grid,[13 1],'Scrollable','on','Padding',[4 4 4 4]);
            side.RowHeight=repmat({'fit'},1,13); side.RowHeight{2}=100;
            uilabel(side,'Text','Image Processing Lab','FontSize',17,'FontWeight','bold');
            app.Nav=uilistbox(side,'Items',{'Fourier filtering','Fourier intuition','Intensity & filtering'}, ...
                'Value','Fourier filtering','Tag','nav','ValueChangedFcn',@(~,~) app.showPage());
            uibutton(side,'Text','Upload image or array','Tag','upload','ButtonPushedFcn',@(~,~) app.chooseFile());
            app.Side.name=uilabel(side,'Text','','WordWrap','on');
            app.Side.info=uilabel(side,'Text','','WordWrap','on','Tag','info');
            app.Side.layout=uidropdown(side,'Items',{'Color (Y, X, C)','Volume (Z, Y, X)'},'Tag','layout', ...
                'ValueChangedFcn',@(~,~) app.refreshImage());
            app.Side.frameLabel=uilabel(side,'Text','Frame (T): 0');
            app.Side.frame=uislider(side,'Limits',[0 1],'Tag','frame','ValueChangedFcn',@(~,~) app.refreshImage());
            app.Side.sliceLabel=uilabel(side,'Text','Slice (Z): 0');
            app.Side.slice=uislider(side,'Limits',[0 1],'Tag','slice','ValueChangedFcn',@(~,~) app.refreshImage());
            app.Side.gray=uicheckbox(side,'Text','Display RGB as grayscale','Tag','grayscale', ...
                'ValueChangedFcn',@(~,~) app.refreshImage());
            app.Side.note=uilabel(side,'Text','Frequency and intensity operations use grayscale luminance.','WordWrap','on');
            app.Page=uipanel(grid,'BorderType','none');
        end

        function loadDefault(app)  % no-test-required: UI only
            if exist('cameraman.tif','file')
                sample=imread('cameraman.tif');
            else
                [X,Y]=meshgrid(linspace(-1,1,256));
                sample=uint8(255*(0.5+0.5*sin(8*pi*X).*cos(6*pi*Y)));
            end
            app.setImage(sample,'Sample: camera');
        end

        function chooseFile(app)  % no-test-required: UI only
            [file,path]=uigetfile({'*.png;*.jpg;*.jpeg;*.npy;*.tif;*.tiff;*.bmp;*.mat','Images and arrays'}, ...
                'Select image or array');
            if isequal(file,0), return; end
            try
                app.openFile(fullfile(path,file));
            catch err
                uialert(app.UIFigure,err.message,'Could not load image');
            end
        end

        function setImage(app,data,name)  % no-test-required: UI only
            app.Data=data; app.ImageName=name;
            app.Side.frame.Value=0; app.Side.slice.Value=0;
            if ImageProcessingFunctions.isColor(data)
                app.Side.layout.Value='Color (Y, X, C)';
            else
                app.Side.layout.Value='Volume (Z, Y, X)';
            end
            values=double(data(:));
            shape=strjoin(string(size(data)),', ');
            app.Side.name.Text=name;
            app.Side.info.Text=sprintf('Shape (%s)\nData type %s\nRange %.5g to %.5g',shape,class(data),min(values),max(values));
            app.refreshImage();
        end

        function refreshImage(app)  % no-test-required: UI only
            x=app.Data;
            choice=ndims(x)==3 && any(size(x,3)==[3 4]);
            app.Side.layout.Visible=choice;
            frames=0; depth=0;
            if ndims(x)==4
                frames=size(x,1); depth=size(x,2);
            elseif ndims(x)==3 && strcmp(app.Side.layout.Value,'Volume (Z, Y, X)')
                depth=size(x,1);
            end
            t=app.indexControl(app.Side.frame,app.Side.frameLabel,'Frame (T)',frames);
            z=app.indexControl(app.Side.slice,app.Side.sliceLabel,'Slice (Z)',depth);
            if ndims(x)==4
                x=reshape(x(t+1,z+1,:,:),size(x,3),size(x,4));
            elseif depth>0
                x=reshape(x(z+1,:,:),size(x,2),size(x,3));
            end
            color=ImageProcessingFunctions.isColor(x);
            app.Side.note.Visible=color;
            app.Active=ImageProcessingFunctions.normalize01(ImageProcessingFunctions.toGrayscale(x));
            if color && app.Side.gray.Value
                app.Preview=ImageProcessingFunctions.toGrayscale(x);
            else
                app.Preview=x;
            end
            app.showPage();
        end

        function index=indexControl(~,slider,label,name,count)  % no-test-required: UI only
            slider.Visible=count>1; label.Visible=count>0;
            index=0;
            if count>1
                slider.Limits=[0 count-1];
                index=round(slider.Value); slider.Value=index;
            end
            label.Text=sprintf('%s: %d',name,index);
        end

        function showPage(app)  % no-test-required: UI only
            app.stopAnimation();
            delete(app.Page.Children);
            switch app.Nav.Value
                case 'Fourier filtering', app.buildFourier();
                case 'Fourier intuition', app.buildIntuition();
                otherwise, app.buildIntensity();
            end
        end

        %% Layout helpers
        function g=pageGrid(~,parent,heights)  % no-test-required: UI only
            g=uigridlayout(parent,[numel(heights) 1],'Scrollable','on');
            g.ColumnWidth={'1x'}; g.RowHeight=heights;
        end

        function g=row(~,parent,count,index)  % no-test-required: UI only
            g=uigridlayout(parent,[1 count],'Padding',[0 0 0 0]);
            g.ColumnWidth=repmat({'1x'},1,count); g.RowHeight={'1x'};
            g.Layout.Row=index;
        end

        function label=text(~,parent,index,content,varargin)  % no-test-required: UI only
            label=uilabel(parent,'Text',content,'WordWrap','on',varargin{:});
            label.Layout.Row=index;
        end

        function control=dropdown(app,parent,name,items,value,tag,callback)  % no-test-required: UI only
            box=app.field(parent,name);
            control=uidropdown(box,'Items',items,'Value',value,'Tag',tag,'ValueChangedFcn',@(~,~) callback());
        end

        function box=field(~,parent,name)  % no-test-required: UI only
            box=uigridlayout(parent,[3 1],'Padding',[0 0 0 0],'RowSpacing',2);
            box.RowHeight={'fit','fit','1x'};
            uilabel(box,'Text',name);
        end

        function control=slider(app,parent,name,limits,value,step,tag,callback)  % no-test-required: UI only
            box=app.field(parent,name);
            title=box.Children(1);
            control=uislider(box,'Limits',limits,'Value',value,'Tag',tag);
            title.Text=sprintf('%s: %g',name,value);
            control.ValueChangedFcn=@(source,~) changed(source);
            function changed(source)  % no-test-required: UI only
                snapped=limits(1)+round((source.Value-limits(1))/step)*step;
                source.Value=min(max(round(snapped,6),limits(1)),limits(2));
                title.Text=sprintf('%s: %g',name,source.Value);
                callback();
            end
        end

        function ax=axesAt(~,parent,column,name)  % no-test-required: UI only
            ax=uiaxes(parent,'Tag',name);
            ax.Layout.Row=1; ax.Layout.Column=column;
        end

        function showImage(~,ax,image,name,map,limits)  % no-test-required: UI only
            cla(ax);
            if ndims(image)==3
                image=ImageProcessingFunctions.displayRGB(image);
            else
                image=double(image);
            end
            imagesc(ax,[0 size(image,2)-1],[0 size(image,1)-1],image);
            axis(ax,'image'); ax.YDir='reverse';
            if ndims(image)==2
                if nargin>5 && limits(2)>limits(1), clim(ax,limits); end
                if nargin<5 || isempty(map), map='gray'; end
                colormap(ax,map); colorbar(ax);
            end
            title(ax,name); xlabel(ax,'x (pixels)'); ylabel(ax,'y (pixels)');
        end

        %% Fourier filtering page
        function buildFourier(app)  % no-test-required: UI only
            g=app.pageGrid(app.Page,{'fit','fit',70,'fit',340,340,'fit'});
            app.text(g,1,'Fourier filtering','FontSize',22,'FontWeight','bold');
            app.text(g,2,'Explore how frequency-domain masks change the spatial image.');
            controls=app.row(g,4,3);
            caption=app.text(g,4,'','Tag','filterNote');
            images=app.row(g,3,5); masks=app.row(g,2,6);
            ax=[app.axesAt(images,1,'original'), app.axesAt(images,2,'spectrum'), app.axesAt(images,3,'filtered'), ...
                app.axesAt(masks,1,'mask'), app.axesAt(masks,2,'masked')];
            radius=max(1,ceil(hypot(floor(size(app.Active,1)/2),floor(size(app.Active,2)/2))));
            kind=app.dropdown(controls,'Filter type',{'Low-pass','High-pass','Band-pass'},'Low-pass','kind',@update);
            profile=app.dropdown(controls,'Filter shape',{'Ideal','Gaussian'},'Ideal','profile',@update);
            cutoff=app.slider(controls,'Cutoff radius D0 (frequency bins)',[0.1 radius],min(30,radius),0.1,'cutoff',@update);
            width=app.slider(controls,'Band width (frequency bins)',[0.1 radius],min(20,radius),0.1,'width',@update);
            app.text(g,7,sprintf(['How to read these visualizations\n\n' ...
                'The Fourier transform represents the image as a sum of sinusoidal spatial patterns. The log-magnitude spectrum places the zero-frequency (mean-intensity) component at the centre: bright points near the centre encode slow, smooth variations, while points farther away encode fine edges and texture.\n\n' ...
                '- Filter type: Low-pass keeps slow variations and suppresses detail, high-pass preserves edges and removes smooth shading, and band-pass keeps a selected range of spatial frequencies.\n' ...
                '- Filter shape: An ideal filter creates a hard cutoff, which can introduce ringing artifacts. A Gaussian filter transitions gradually and usually looks more natural.\n' ...
                '- Cutoff radius: Increase it to retain more high-frequency detail; decrease it for stronger smoothing.\n' ...
                '- Band width: This is most important for band-pass filtering. A narrow band isolates specific scales, while a wider band retains more surrounding frequencies.\n\n' ...
                'The mask and masked spectrum show exactly which frequency components were retained before the inverse FFT reconstructs the filtered spatial image. Try a small Gaussian cutoff change first, then switch to ideal filtering to compare the sharp edge and ringing behaviour.']));
            app.showImage(ax(1),app.Preview,'Original spatial image');
            update();

            function update()
                width.Enable=strcmp(kind.Value,'Band-pass');
                notes.Lowpass='Keeps frequencies near the centre of the spectrum: smooth shading stays, edges and noise are reduced.';
                notes.Highpass='Removes frequencies near the centre, including the mean: edges and texture stay, smooth areas go to zero.';
                notes.Bandpass='Keeps a ring of frequencies around the cutoff radius, isolating detail of one particular scale.';
                shapes.Ideal='Gain is exactly 0 or 1. The sharp cutoff is selective but causes ringing (Gibbs phenomenon).';
                shapes.Gaussian='Gain changes smoothly, so there is no ringing, but the separation between frequencies is less sharp.';
                caption.Text=sprintf('%s: %s\n%s: %s',kind.Value,notes.(erase(kind.Value,'-')),profile.Value,shapes.(profile.Value));
                mask=ImageProcessingFunctions.frequencyMask(size(app.Active),kind.Value,profile.Value,cutoff.Value,width.Value);
                [spectrum,masked,filtered]=ImageProcessingFunctions.fftFilter(app.Active,mask);
                app.showImage(ax(2),20*log1p(abs(spectrum)),'Log-magnitude spectrum','hot');
                app.showImage(ax(3),filtered,'Filtered spatial image');
                app.showImage(ax(4),mask,'Frequency mask','parula',[0 1]);
                app.showImage(ax(5),20*log1p(abs(masked)),'Masked log-magnitude spectrum','hot');
            end
        end

        %% Fourier intuition page
        function buildIntuition(app)  % no-test-required: UI only
            g=app.pageGrid(app.Page,{'fit','fit',230,900});
            app.text(g,1,'Fourier intuition','FontSize',22,'FontWeight','bold');
            app.text(g,2,'Build a signal from waves, then explore its spectrum, convolution and sampling.');
            controls=app.row(g,3,3);
            tabs=uitabgroup(g,'Tag','intuitionTabs'); tabs.Layout.Row=4;
            decomposition=uitab(tabs,'Title','Wave decomposition');
            convolution=uitab(tabs,'Title','Convolution');
            nyquist=uitab(tabs,'Title','Nyquist filtering');
            defaults=[3 1 0; 8 0.6 0; 15 0.35 0];
            sliders=gobjects(3,3);
            for k=1:3
                panel=uipanel(controls,'Title',sprintf('Wave %d',k));
                inner=uigridlayout(panel,[3 1],'Padding',[6 2 6 2],'RowSpacing',0);
                inner.RowHeight={'1x','1x','1x'};
                sliders(k,1)=app.slider(inner,'Frequency (cycles / interval)',[1 30],defaults(k,1),1,sprintf('frequency%d',k),@update);
                sliders(k,2)=app.slider(inner,'Amplitude',[0 2],defaults(k,2),0.05,sprintf('amplitude%d',k),@update);
                sliders(k,3)=app.slider(inner,'Phase (radians)',[-3.14 3.14],defaults(k,3),0.01,sprintf('phase%d',k),@update);
            end
            refresh={app.buildDecomposition(decomposition), app.buildConvolution(convolution), app.buildNyquist(nyquist)};
            tabs.SelectionChangedFcn=@(~,~) app.stopAnimation();
            update();

            function update()
                app.stopAnimation();
                waves=arrayfun(@(s) s.Value,sliders);
                for n=1:numel(refresh), refresh{n}(waves); end
            end
        end

        function apply=buildDecomposition(app,tab)  % no-test-required: UI only
            g=app.pageGrid(tab,{'fit',400,'fit'});
            buttons=app.row(g,6,1);
            plots=app.row(g,2,2);
            signalAxes=app.axesAt(plots,1,'signal'); spectrumAxes=app.axesAt(plots,2,'amplitude');
            app.text(g,3,sprintf(['How to read this decomposition\n\n' ...
                'Any periodic 1D signal can be approximated by adding sine or cosine components of different frequencies. Here, the left plot shows each constituent wave and their sum. The right plot shows the FFT amplitude: each spike identifies a frequency present in the combined signal, and its height indicates the component''s strength.\n\n' ...
                '- Frequency changes how many cycles occur in the interval. Larger values move the corresponding FFT spike to the right.\n' ...
                '- Amplitude changes the height of a wave in the spatial plot and the corresponding FFT spike.\n' ...
                '- Phase shifts a wave left or right. It generally does not change a standard magnitude FFT plot, but it does change how the components reinforce or cancel in the combined signal.\n' ...
                '- Play sweep temporarily moves the first wave through frequencies 1-30, demonstrating how changing one sinusoidal component produces a changing waveform and a shifting spectral spike.\n\n' ...
                'When two or more waves overlap, they interfere constructively or destructively. Removing or attenuating a frequency changes the reconstructed signal in the same way that filtering an FFT spectrum changes an image.']));
            waves=[]; lines=gobjects(1,4); bars=[]; sweep=0;
            uibutton(buttons,'Text','Play sweep','Tag','playSweep', ...
                'ButtonPushedFcn',@(~,~) app.startAnimation(@step,0.14));
            uibutton(buttons,'Text','Pause','Tag','pauseSweep','ButtonPushedFcn',@(~,~) app.stopAnimation());
            apply=@draw;

            function draw(values)
                waves=values; sweep=0;
                [time,components,total,frequencies,amplitudes]=ImageProcessingFunctions.signalValues(waves);
                cla(signalAxes); hold(signalAxes,'on');
                colors=[14 142 135; 229 124 58; 92 113 196]/255;
                for k=1:3, lines(k)=plot(signalAxes,time,components(:,k),'Color',colors(k,:)); end
                lines(4)=plot(signalAxes,time,total,'Color',[41 44 50]/255,'LineWidth',2.5);
                hold(signalAxes,'off');
                reach=sum(waves(:,2))+0.2; ylim(signalAxes,[-reach reach]);
                legend(signalAxes,{'Wave 1','Wave 2','Wave 3','Sum'},'Location','northoutside','Orientation','horizontal');
                title(signalAxes,'Spatial / time-domain signal'); xlabel(signalAxes,'Position / time (intervals)'); ylabel(signalAxes,'Amplitude');
                bars=bar(spectrumAxes,frequencies,amplitudes,'FaceColor',colors(1,:));
                xlim(spectrumAxes,[0 32]); ylim(spectrumAxes,[0 max(0.2,sum(waves(:,2))*1.1)]);
                title(spectrumAxes,'Frequency-domain amplitude'); xlabel(spectrumAxes,'Frequency (cycles / interval)'); ylabel(spectrumAxes,'FFT amplitude');
            end

            function step()
                sweep=mod(sweep,30)+1;
                [~,components,total,~,amplitudes]=ImageProcessingFunctions.signalValues(waves,sweep);
                for k=1:3, lines(k).YData=components(:,k); end
                lines(4).YData=total; bars.YData=amplitudes;
            end
        end

        function apply=buildConvolution(app,tab)  % no-test-required: UI only
            g=app.pageGrid(tab,{70,'fit','fit',170,120,170,300,'fit'});
            controls=app.row(g,2,1);
            note=app.text(g,2,'','Tag','kernelNote');
            buttons=app.row(g,6,3);
            inputAxes=uiaxes(g,'Tag','convInput'); inputAxes.Layout.Row=4;
            kernelAxes=uiaxes(g,'Tag','convKernel'); kernelAxes.Layout.Row=5;
            outputAxes=uiaxes(g,'Tag','convOutput'); outputAxes.Layout.Row=6;
            responseAxes=uiaxes(g,'Tag','convResponse'); responseAxes.Layout.Row=7;
            app.text(g,8,'Each output point is the weighted sum of the input under the kernel. The signal is treated as periodic, so the kernel wraps around the ends. A wider kernel removes more of the higher frequencies.');
            kind=app.dropdown(controls,'Kernel',{'Moving average','Gaussian'},'Moving average','kernel',@redraw);
            width=app.slider(controls,'Kernel width (samples)',[3 101],41,2,'kernelWidth',@redraw);
            signal=[]; time=[]; kernel=[]; output=[]; handles=gobjects(1,3); frame=0;
            positions=[0:8:511, 511];
            uibutton(buttons,'Text','Play convolution','Tag','playConvolution', ...
                'ButtonPushedFcn',@(~,~) app.startAnimation(@step,0.09));
            uibutton(buttons,'Text','Pause','Tag','pauseConvolution','ButtonPushedFcn',@(~,~) app.stopAnimation());
            apply=@draw;

            function draw(waves)
                [time,~,signal]=ImageProcessingFunctions.signalValues(waves);
                redraw();
            end

            function redraw()
                app.stopAnimation(); frame=0;
                if strcmp(kind.Value,'Gaussian')
                    note.Text=['Bell-shaped weights (' char(963) ' = width / 6). Its response falls smoothly, with very small side lobes.'];
                else
                    note.Text='Equal weights. Its frequency response is sinc-like, with zeros and negative side lobes.';
                end
                kernel=ImageProcessingFunctions.convolutionKernel(kind.Value,width.Value);
                output=ImageProcessingFunctions.periodicConvolve(signal,kernel);
                reach=max(max(abs(signal)),0.1)*1.1;
                plot(inputAxes,time,signal,'Color',[41 44 50]/255); ylim(inputAxes,[-reach reach]); title(inputAxes,'Input signal');
                handles(1)=area(kernelAxes,time,zeros(size(time)),'FaceColor',[229 124 58]/255);
                ylim(kernelAxes,[0 max(kernel)*1.2]); title(kernelAxes,'Kernel at the current shift');
                cla(outputAxes); hold(outputAxes,'on');
                handles(2)=plot(outputAxes,time,nan(size(time)),'Color',[14 142 135]/255,'LineWidth',2.5);
                handles(3)=plot(outputAxes,time(1),output(1),'o','MarkerSize',9,'MarkerFaceColor',[229 124 58]/255);
                hold(outputAxes,'off'); ylim(outputAxes,[-reach reach]); title(outputAxes,'Convolution output');
                xlabel(outputAxes,'Position / time (intervals)');
                show(128);

                frequencies=(0:32).';
                spectra=[abs(fft(signal)), abs(fft(output))]*2/numel(signal);
                response=abs(fft(ImageProcessingFunctions.placeKernel(kernel,0,numel(signal))));
                yyaxis(responseAxes,'left'); bars=bar(responseAxes,frequencies,spectra(1:33,:));
                bars(1).FaceColor=[184 188 196]/255; bars(2).FaceColor=[14 142 135]/255; ylabel(responseAxes,'Amplitude');
                yyaxis(responseAxes,'right'); plot(responseAxes,frequencies,response(1:33),'Color',[229 124 58]/255,'LineWidth',2);
                ylim(responseAxes,[0 1.05]); ylabel(responseAxes,'Gain');
                legend(responseAxes,{'Input amplitude','Output amplitude','Kernel gain'},'Location','southoutside','Orientation','horizontal');
                xlabel(responseAxes,'Frequency (cycles / interval)');
                title(responseAxes,['Convolution theorem: output spectrum = input spectrum ' char(215) ' kernel spectrum']);
            end

            function show(position)  % no-test-required: UI only
                handles(1).YData=ImageProcessingFunctions.placeKernel(kernel,position,numel(signal));
                built=output; built(position+2:end)=NaN;
                handles(2).YData=built;
                handles(3).XData=time(position+1); handles(3).YData=output(position+1);
            end

            function step()  % no-test-required: UI only
                frame=mod(frame,numel(positions))+1;
                show(positions(frame));
            end
        end

        function apply=buildNyquist(app,tab)  % no-test-required: UI only
            g=app.pageGrid(tab,{70,'fit','fit',420,'fit'});
            controls=app.row(g,2,1);
            frequencyLabel=app.text(g,2,'','Tag','nyquistFrequency','FontWeight','bold');
            messages=app.text(g,3,'','Tag','aliasMessages');
            plots=app.row(g,2,4);
            samplingAxes=app.axesAt(plots,1,'sampling'); spectrumAxes=app.axesAt(plots,2,'samplingSpectrum');
            app.text(g,5,'Sampling can only represent frequencies below half the sampling rate. Higher frequencies alias: they reappear as false low frequencies that cannot be removed afterwards. The Nyquist filter is an ideal low-pass that removes them before sampling, trading lost detail for a reconstruction without false patterns.');
            rate=app.slider(controls,'Sampling rate (samples / interval)',[4 80],20,1,'samplingRate',@redraw);
            filtering=uicheckbox(controls,'Text','Apply Nyquist (anti-aliasing) filter before sampling', ...
                'Tag','nyquistFilter','WordWrap','on','ValueChangedFcn',@(~,~) redraw());
            waves=[];
            apply=@draw;

            function draw(values)  % no-test-required: UI only
                waves=values;
                redraw();
            end

            function redraw()  % no-test-required: UI only
                nyquist=rate.Value/2;
                frequencyLabel.Text=sprintf('Nyquist frequency: %g cycles / interval',nyquist);
                notes={};
                for k=find(waves(:,2)~=0 & waves(:,1)>=nyquist).'
                    frequency=waves(k,1);
                    if filtering.Value
                        notes{end+1}=sprintf('Wave %d (%d cycles) is removed by the filter.',k,frequency); %#ok<AGROW>
                    elseif frequency==nyquist
                        notes{end+1}=sprintf('Wave %d is exactly at the Nyquist frequency, so its samples depend on its phase.',k); %#ok<AGROW>
                    else
                        alias=ImageProcessingFunctions.aliasFrequency(frequency,rate.Value);
                        notes{end+1}=sprintf('Wave %d (%d cycles) aliases to %g cycles.',k,frequency,alias); %#ok<AGROW>
                    end
                end
                messages.Text=strjoin(notes,newline);
                messages.FontColor=[0.75 0.35 0];
                if filtering.Value, messages.FontColor=[0 0.35 0.75]; end

                [time,~,original,frequencies,originalAmplitude]=ImageProcessingFunctions.signalValues(waves);
                sampled=waves;
                if filtering.Value, sampled=ImageProcessingFunctions.nyquistFilter(waves,rate.Value); end
                [sampleTimes,samples,reconstructed]=ImageProcessingFunctions.sampleAndReconstruct(sampled,rate.Value,numel(time));
                amplitude=2*abs(fft(reconstructed))/numel(time);
                amplitude=amplitude(1:numel(frequencies)); amplitude(1)=amplitude(1)/2;

                cla(samplingAxes); hold(samplingAxes,'on');
                plot(samplingAxes,time,original,'Color',[184 188 196]/255,'LineWidth',2.5);
                plot(samplingAxes,time,reconstructed,'Color',[14 142 135]/255);
                plot(samplingAxes,sampleTimes,samples,'o','Color',[229 124 58]/255,'MarkerFaceColor',[229 124 58]/255);
                hold(samplingAxes,'off');
                legend(samplingAxes,{'Original','Reconstructed','Samples'},'Location','southoutside','Orientation','horizontal');
                title(samplingAxes,'Sampling and reconstruction'); xlabel(samplingAxes,'Position / time (intervals)');
                bars=bar(spectrumAxes,frequencies(1:43),[originalAmplitude(1:43), amplitude(1:43)]);
                bars(1).FaceColor=[184 188 196]/255; bars(2).FaceColor=[14 142 135]/255;
                xline(spectrumAxes,nyquist,'--','Color',[229 124 58]/255,'LineWidth',2,'HandleVisibility','off');
                xlim(spectrumAxes,[0 42]);
                legend(spectrumAxes,{'Original spectrum','Reconstructed spectrum'},'Location','southoutside','Orientation','horizontal');
                title(spectrumAxes,'Spectrum'); xlabel(spectrumAxes,'Frequency (cycles / interval)');
            end
        end

        function startAnimation(app,step,period)  % no-test-required: UI only
            app.stopAnimation();
            app.Timer=timer('ExecutionMode','fixedSpacing','Period',period,'TimerFcn',@(~,~) step(), ...
                'BusyMode','drop');
            start(app.Timer);
        end

        function stopAnimation(app)  % no-test-required: UI only
            if ~isempty(app.Timer) && isvalid(app.Timer), stop(app.Timer); delete(app.Timer); end
            app.Timer=[];
        end

        %% Intensity and filtering page
        function buildIntensity(app)  % no-test-required: UI only
            g=app.pageGrid(app.Page,{'fit','1x'});
            g.Scrollable='off';
            app.text(g,1,'Intensity & filtering','FontSize',22,'FontWeight','bold');
            tabs=uitabgroup(g,'Tag','intensityTabs'); tabs.Layout.Row=2;
            app.buildGamma(uitab(tabs,'Title','Gamma correction'));
            app.buildThreshold(uitab(tabs,'Title','Thresholding'));
            app.buildCompare(uitab(tabs,'Title','Spatial vs frequency'));
            app.buildOperations(uitab(tabs,'Title','Image operations'));
            app.buildSegmentation(uitab(tabs,'Title','Segmentation'));
        end

        function buildGamma(app,tab)  % no-test-required: UI only
            g=app.pageGrid(tab,{70,340,'fit'});
            controls=app.row(g,2,1);
            plots=app.row(g,2,2);
            curve=app.axesAt(plots,1,'gammaCurve'); result=app.axesAt(plots,2,'gammaImage');
            app.text(g,3,sprintf(['Gamma correction theory\n\n' ...
                'Gamma correction applies a point-wise intensity transform O = I^gamma after the image is normalized to [0, 1]. It changes relative brightness without changing spatial structure. A gamma below 1 lifts shadows and makes dark pixels brighter, while gamma above 1 compresses highlights and makes the image darker. The curve shows exactly how each input intensity maps to an output intensity: points above the diagonal brighten, and points below it darken.\n\n' ...
                'Adjust gamma in small steps and watch the curve and image together. For example, gamma 0.5 is useful for revealing mid-dark details, while gamma 2.0 emphasizes stronger bright/dark separation.']));
            gamma=app.slider(controls,'Gamma',[0.1 5],1,0.05,'gamma',@update);
            update();

            function update()
                x=linspace(0,1,256);
                plot(curve,x,x.^gamma.Value,'Color',[14 142 135]/255,'LineWidth',3);
                title(curve,'Intensity transfer curve'); xlabel(curve,'Input intensity'); ylabel(curve,'Output intensity');
                app.showImage(result,app.Active.^gamma.Value,'Gamma-corrected image','gray',[0 1]);
            end
        end

        function buildThreshold(app,tab)  % no-test-required: UI only
            g=app.pageGrid(tab,{70,'fit',340,'fit'});
            controls=app.row(g,3,1);
            caption=app.text(g,2,'','Tag','thresholdCaption');
            plots=app.row(g,2,3);
            histogramAxes=app.axesAt(plots,1,'histogram'); result=app.axesAt(plots,2,'thresholded');
            app.text(g,4,sprintf(['Thresholding theory\n\n' ...
                'Thresholding converts a grayscale image into a binary decision: pixels on one side of the threshold become foreground, and pixels on the other side become background. The histogram shows the number of pixels at each intensity, while the vertical line marks the selected cutoff.\n\n' ...
                '- Manual is useful when you know the desired intensity range or want to isolate a specific object.\n' ...
                '- Otsu automatically chooses a threshold that seeks to minimize within-class variance, or equivalently maximize separation between the foreground and background intensity distributions.\n\n' ...
                'Lowering or raising the manual threshold changes which pixels qualify as foreground. Otsu is a good starting point, but it can be less effective for highly overlapping or strongly biased distributions.']));
            method=app.dropdown(controls,'Threshold method',{'Manual','Otsu'},'Manual','thresholdMethod',@update);
            manual=app.slider(controls,'Threshold',[0 1],0.5,0.005,'threshold',@update);
            update();

            function update()
                manual.Enable=strcmp(method.Value,'Manual');
                [~,cutoff]=ImageProcessingFunctions.thresholdSegment(app.Active,manual.Value,method.Value);
                caption.Text=sprintf('Threshold: %.4f',cutoff);
                histogram(histogramAxes,app.Active(:),linspace(0,1,129),'FaceColor',[14 142 135]/255);
                xline(histogramAxes,cutoff,'Color',[215 91 69]/255,'LineWidth',3);
                title(histogramAxes,'Intensity histogram and threshold'); xlabel(histogramAxes,'Intensity'); ylabel(histogramAxes,'Pixel count');
                app.showImage(result,app.Active>cutoff,'Thresholded image','gray',[0 1]);
            end
        end

        function buildCompare(app,tab)  % no-test-required: UI only
            g=app.pageGrid(tab,{70,'fit',320,'fit','fit'});
            controls=app.row(g,2,1);
            caption=app.text(g,2,'');
            plots=app.row(g,3,3);
            ax=[app.axesAt(plots,1,'spatial'), app.axesAt(plots,2,'frequency'), app.axesAt(plots,3,'difference')];
            maximum=app.text(g,4,'','Tag','maxDifference');
            app.text(g,5,sprintf(['Spatial and frequency filtering theory\n\n' ...
                'These views implement the convolution theorem: spatial convolution corresponds to point-wise multiplication in the frequency domain. Smooth uses a local averaging kernel to reduce rapid intensity changes. Sharpen emphasizes edges by subtracting local average information and strengthening local contrast.\n\n' ...
                '- Spatial convolution applies the selected odd-sized kernel directly to each neighborhood.\n' ...
                '- Frequency filtering FFT-transforms the image and kernel, then multiplies the spectra and applies the inverse FFT.\n' ...
                '- The difference heatmap measures the absolute pixel error between the two implementations. A small value indicates good agreement; a larger value can indicate mismatched boundary treatment or numerical effects.\n\n' ...
                'The controls switch both the kernel family and neighborhood size. Use Smooth with a larger kernel to suppress more fine detail, or use Sharpen with a larger kernel to emphasize broader edge transitions. Very large kernels can also increase ringing or make the output look less localized. Both methods use periodic boundaries here so their edge behavior is consistent.']));
            operation=app.dropdown(controls,'Filter',{'Smooth','Sharpen'},'Smooth','compareOperation',@update);
            sizes=app.dropdown(controls,'Filter size',{'3','5','7','9'},'3','compareSize',@update);
            update();

            function update()
                n=str2double(sizes.Value);
                caption.Text=sprintf('Both methods use the same %d x %d kernel and periodic boundary conditions.',n,n);
                [spatial,frequency]=ImageProcessingFunctions.compareConvolution(app.Active,operation.Value,n);
                difference=abs(spatial-frequency);
                limits=[min(min(spatial(:)),min(frequency(:))), max(max(spatial(:)),max(frequency(:)))];
                app.showImage(ax(1),spatial,'Spatial convolution','gray',limits);
                app.showImage(ax(2),frequency,'Frequency multiplication','gray',limits);
                app.showImage(ax(3),difference,'Absolute pixel difference','hot');
                maximum.Text=sprintf('Maximum absolute difference: %.3e',max(difference(:)));
            end
        end

        function buildOperations(app,tab)  % no-test-required: UI only
            g=app.pageGrid(tab,{70,'fit',70,70,'fit',340,'fit'});
            top=app.row(g,4,1);
            noiseNote=app.text(g,2,'','Tag','noiseNote');
            first=app.row(g,4,3); second=app.row(g,4,4);
            note=app.text(g,5,'','Tag','operationNote');
            plots=uigridlayout(g,[1 1],'Padding',[0 0 0 0]); plots.Layout.Row=6;
            theory=app.text(g,7,'','Tag','operationTheory');
            operation=app.dropdown(top,'Operation',{'Denoising','Blurring','Edge detection','Geometric transform'}, ...
                'Denoising','operation',@rebuild);
            controls=struct();
            rebuild();

            function rebuild()
                delete(first.Children); delete(second.Children);
                controls=struct();
                denoising=strcmp(operation.Value,'Denoising');
                switch operation.Value
                    case 'Denoising'
                        controls.noise=app.dropdown(first,'Noise type',{'Gaussian','Salt & pepper','Speckle','None'},'Gaussian','noiseType',@update);
                        controls.amount=app.slider(first,'Noise strength',[0.01 0.5],0.1,0.01,'noiseAmount',@update);
                        controls.probability=app.slider(first,'Salt/pepper probability',[0.01 0.5],0.05,0.01,'noiseProbability',@update);
                        box=app.field(first,'Noise seed');
                        controls.seed=uispinner(box,'Limits',[0 999999],'Value',42,'RoundFractionalValues','on', ...
                            'Tag','noiseSeed','ValueChangedFcn',@(~,~) update());
                        controls.method=app.dropdown(second,'Denoising method',{'Gaussian','Median','Mean'},'Gaussian','method',@update);
                        controls.sigma=app.slider(second,'Sigma / strength',[0.1 5],1,0.1,'sigma',@update);
                        controls.size=app.dropdown(second,'Filter size',{'3','5','7','9'},'3','filterSize',@update);
                    case 'Blurring'
                        controls.method=app.dropdown(first,'Blur method',{'Gaussian','Mean','Median'},'Gaussian','method',@update);
                        controls.size=app.dropdown(first,'Filter size',{'3','5','7','9'},'5','filterSize',@update);
                        controls.sigma=app.slider(first,'Gaussian sigma',[0.1 5],1,0.1,'sigma',@update);
                    case 'Edge detection'
                        controls.method=app.dropdown(first,'Edge operator',{'Sobel','Laplacian','Canny'},'Sobel','method',@update);
                        controls.size=app.dropdown(first,'Filter size',{'3','5','7','9'},'3','filterSize',@update);
                    otherwise
                        controls.method=app.dropdown(first,'Transform', ...
                            {'Rotate','Scale','Mirror horizontally','Mirror vertically','Translate'},'Rotate','method',@transformChanged);
                end
                noiseNote.Visible=denoising;
                g.RowHeight{4}=70*denoising;
                delete(plots.Children);
                plots.ColumnWidth=repmat({'1x'},1,2+denoising); plots.RowHeight={'1x'};
                for k=1:2+denoising, app.axesAt(plots,k,sprintf('operationImage%d',k)); end
                if strcmp(operation.Value,'Geometric transform'), transformChanged(); else, update(); end
            end

            function transformChanged()  % no-test-required: UI only
                method=controls.method;
                delete(first.Children(first.Children~=method.Parent));
                controls=struct('method',method);
                switch method.Value
                    case 'Rotate'
                        controls.angle=app.slider(first,'Rotation angle',[-180 180],0,1,'angle',@update);
                    case 'Scale'
                        controls.scale=app.slider(first,'Scale factor',[0.1 2],1,0.05,'scale',@update);
                    case 'Translate'
                        controls.offsetX=app.slider(first,'Horizontal offset',[-100 100],0,1,'offsetX',@update);
                        controls.offsetY=app.slider(first,'Vertical offset',[-100 100],0,1,'offsetY',@update);
                end
                update();
            end

            function update()
                ax=arrayfun(@(k) findobj(plots,'Tag',sprintf('operationImage%d',k)),1:2+strcmp(operation.Value,'Denoising'));
                image=app.Active;
                app.showImage(ax(1),image,'Original image');
                switch operation.Value
                    case 'Denoising'
                        noise=controls.noise.Value;
                        controls.amount.Enable=any(strcmp(noise,{'Gaussian','Speckle'}));
                        controls.probability.Enable=strcmp(noise,'Salt & pepper');
                        switch noise
                            case 'Gaussian', description='Additive, zero-mean noise that is independent of the signal, such as electronic sensor noise.';
                            case 'Salt & pepper', description='Randomly chosen pixels become black or white, such as dead pixels or transmission errors.';
                            case 'Speckle', description='Multiplicative noise whose size grows with intensity, as seen in ultrasound, radar and laser images.';
                            otherwise, description='No noise is added, which shows what the denoising filter does to clean detail.';
                        end
                        noiseNote.Text=sprintf('%s noise: %s',noise,description);
                        noisy=ImageProcessingFunctions.addNoise(image,noise,controls.amount.Value,controls.probability.Value,controls.seed.Value);
                        switch controls.method.Value
                            case 'Gaussian', description='Distance-weighted average controlled by sigma (filter size is not used). Good for Gaussian noise; blurs edges.';
                            case 'Median', description='Middle value of each window (sigma is not used). Removes isolated impulses while keeping step edges.';
                            otherwise, description='Unweighted window average (sigma is not used). Reduces random noise but blurs edges strongly.';
                        end
                        note.Text=sprintf('%s denoising: %s',controls.method.Value,description);
                        result=ImageProcessingFunctions.denoiseImage(noisy,controls.method.Value,controls.sigma.Value,str2double(controls.size.Value));
                        app.showImage(ax(2),noisy,'Noisy image','gray',[0 1]);
                        app.showImage(ax(3),ImageProcessingFunctions.normalize01(result),'Denoised image','gray',[0 1]);
                        explanation='Denoising estimates a cleaner pixel value from the noisy copy. Gaussian denoising reduces smooth additive noise, median filtering is strong against isolated impulses, and mean filtering averages nearby pixels. Change the noise type and seed to compare how each method responds.';
                    case 'Blurring'
                        switch controls.method.Value
                            case 'Gaussian', description='Smooth, isotropic low-pass filter. Strength is set by sigma; filter size is not used.';
                            case 'Mean', description='Box filter over the chosen window; sigma is not used. Can leave blocky or streaked artefacts.';
                            otherwise, description='Non-linear window median; sigma is not used. Removes small bright or dark details, keeps large edges.';
                        end
                        note.Text=sprintf('%s blur: %s',controls.method.Value,description);
                        result=ImageProcessingFunctions.blurImage(image,controls.method.Value,str2double(controls.size.Value),controls.sigma.Value);
                        explanation='Blurring attenuates fine spatial detail. Gaussian blur applies a smooth weighted neighborhood, mean blur applies equal weights, and median blur preserves edges better when bright or dark outliers are present.';
                    case 'Edge detection'
                        switch controls.method.Value
                            case 'Sobel', description='First derivative: gradient magnitude. Sizes above 3 smooth the resulting edge map.';
                            case 'Laplacian', description='Second derivative: edges are sign changes, so flat areas appear mid-grey. Sizes above 3 smooth the result.';
                            otherwise, description='Multi-stage detector giving thin, connected binary edges (sigma = 1). Filter size is not used.';
                        end
                        note.Text=sprintf('%s: %s',controls.method.Value,description);
                        result=ImageProcessingFunctions.detectEdges(image,controls.method.Value,str2double(controls.size.Value));
                        explanation='Edge detection highlights rapid intensity changes. Sobel estimates gradients by direction, Laplacian detects curvature, and Canny adds gradient suppression and hysteresis thresholding to produce cleaner edge maps.';
                    otherwise
                        transform=controls.method.Value;
                        values=struct('angle',0,'scale',1,'offsetX',0,'offsetY',0);
                        for name=fieldnames(values).'
                            if isfield(controls,name{1}), values.(name{1})=controls.(name{1}).Value; end
                        end
                        switch transform
                            case 'Rotate', description='Turns the image about its centre with bilinear interpolation. Corners leaving the frame are lost.';
                            case 'Scale', description='Zooms about the centre with bilinear interpolation, then crops or pads to the original size.';
                            case 'Mirror horizontally', description='Reverses the order of the columns (left becomes right). No interpolation is needed.';
                            case 'Mirror vertically', description='Reverses the order of the rows (top becomes bottom). No interpolation is needed.';
                            otherwise, description='Moves the image right and down by positive offsets. Uncovered pixels are filled with zero.';
                        end
                        note.Text=sprintf('%s: %s',transform,description);
                        result=ImageProcessingFunctions.geometricTransform(image,transform,values.angle,values.scale,values.offsetX,values.offsetY);
                        explanation='Geometric transforms change pixel coordinates rather than intensity. Rotation and translation use interpolation and fill uncovered areas, scaling zooms around the image center, and mirroring reverses pixels across the vertical or horizontal axis.';
                end
                if ~strcmp(operation.Value,'Denoising')
                    app.showImage(ax(2),ImageProcessingFunctions.normalize01(result),[operation.Value ' result'],'gray',[0 1]);
                end
                theory.Text=sprintf('%s theory\n\n%s',operation.Value,explanation);
            end
        end

        function buildSegmentation(app,tab)  % no-test-required: UI only
            g=app.pageGrid(tab,{70,'fit',70,420,'fit',0,0,0,'fit'});
            top=app.row(g,3,1);
            note=app.text(g,2,'','Tag','segmentationNote');
            controlRow=app.row(g,3,3);
            plots=uigridlayout(g,[1 1],'Padding',[0 0 0 0]); plots.Layout.Row=4;
            caption=app.text(g,5,'','Tag','segmentationCaption');
            regionControls=app.row(g,3,6);
            regionInfo=app.text(g,7,'','Tag','regionInfo');
            regionGrid=uigridlayout(g,[1 4],'Padding',[0 0 0 0],'Tag','regionGrid'); regionGrid.Layout.Row=8;
            theory=app.text(g,9,'','Tag','segmentationTheory');
            method=app.dropdown(top,'Segmentation method',{'Threshold','Contours','Hough transform'},'Threshold','segmentation',@rebuild);
            box=app.field(regionControls,'Minimum region size (pixels)');
            minimum=uispinner(box,'Limits',[1 numel(app.Active)],'Value',min(50,numel(app.Active)), ...
                'RoundFractionalValues','on','Tag','minRegion','ValueChangedFcn',@(~,~) update());
            box=app.field(regionControls,'Region page');
            page=uispinner(box,'Limits',[1 2],'Value',1,'RoundFractionalValues','on','Tag','regionPage', ...
                'ValueChangedFcn',@(~,~) update());
            controls=struct();
            rebuild();

            function rebuild()  % no-test-required: UI only
                delete(controlRow.Children);
                controls=struct();
                page.Value=1;
                switch method.Value
                    case 'Hough transform'
                        controls.feature=app.dropdown(controlRow,'Hough feature',{'Lines','Circles'},'Lines','houghFeature',@featureChanged);
                        featureChanged();
                    otherwise
                        controls.source=app.dropdown(controlRow,'Threshold source',{'Manual','Otsu'},'Manual','thresholdSource',@update);
                        controls.threshold=app.slider(controlRow,'Threshold',[0 1],0.5,0.005,'segmentationThreshold',@update);
                        update();
                end
            end

            function featureChanged()  % no-test-required: UI only
                feature=controls.feature;
                delete(controlRow.Children(controlRow.Children~=feature.Parent));
                controls=struct('feature',feature);
                if strcmp(feature.Value,'Lines')
                    controls.sigma=app.slider(controlRow,'Canny sigma',[0.5 3],1,0.1,'houghSigma',@update);
                    controls.count=app.slider(controlRow,'Maximum lines',[1 20],8,1,'houghLineCount',@update);
                else
                    controlRow.ColumnWidth=repmat({'1x'},1,4);
                    controls.radiusMin=app.slider(controlRow,'Minimum radius',[3 100],10,1,'radiusMin',@update);
                    controls.radiusMax=app.slider(controlRow,'Maximum radius',[5 150],50,1,'radiusMax',@update);
                    controls.count=app.slider(controlRow,'Maximum circles',[1 20],6,1,'houghCircleCount',@update);
                end
                update();
            end

            function update()  % no-test-required: UI only
                delete(plots.Children);
                image=app.Active;
                hough=strcmp(method.Value,'Hough transform');
                columns=1+strcmp(method.Value,'Threshold');
                plots.ColumnWidth=repmat({'1x'},1,columns); plots.RowHeight={'1x'};
                ax=app.axesAt(plots,1,'segmentationImage');
                switch method.Value
                    case 'Threshold'
                        note.Text='Splits pixels by intensity alone: values at or above the cutoff are foreground.';
                    case 'Contours'
                        note.Text='Draws the boundaries between foreground and background of the thresholded mask.';
                    otherwise
                        note.Text='Finds parametric shapes: edge pixels vote for the lines or circles that pass through them.';
                end
                if hough
                    showHough(ax);
                    showRegions([]);
                    return
                end
                controls.threshold.Enable=strcmp(controls.source.Value,'Manual');
                [mask,cutoff]=ImageProcessingFunctions.thresholdSegment(image,controls.threshold.Value,controls.source.Value);
                if strcmp(method.Value,'Threshold')
                    app.showImage(ax,image,'Original image');
                    app.showImage(app.axesAt(plots,2,'segmentationMask'),mask,'Binary segmentation','parula',[0 1]);
                    caption.Text=sprintf('Selected cutoff: %.4f | foreground pixels: %.1f%%',cutoff,100*mean(mask(:)));
                    explanation='Simple threshold segmentation assigns a pixel to foreground when its normalized intensity is at or above the cutoff. Otsu estimates a cutoff by separating the image histogram into two low-variance classes.';
                else
                    contours=ImageProcessingFunctions.findContours(mask);
                    app.showImage(ax,image,'Original image with detected contours');
                    hold(ax,'on');
                    for k=1:numel(contours)
                        plot(ax,contours{k}(:,2)-1,contours{k}(:,1)-1,'Color',[239 77 91]/255,'LineWidth',1.5);
                    end
                    hold(ax,'off');
                    caption.Text=sprintf('Selected cutoff: %.4f | contours found: %d',cutoff,numel(contours));
                    explanation='Contours trace boundaries around the foreground regions of the thresholded mask. Increasing or decreasing the threshold changes the connected regions and may merge, split, or remove contours.';
                end
                theory.Text=sprintf('Segmentation theory\n\n%s',explanation);
                showRegions(mask);
            end

            function showHough(ax)  % no-test-required: UI only
                image=app.Active;
                if strcmp(controls.feature.Value,'Lines')
                    hint='Each edge pixel votes for every (angle, distance) pair of a line through it.';
                    [~,lines]=ImageProcessingFunctions.houghLines(image,controls.sigma.Value,controls.count.Value);
                    app.showImage(ax,image,'Original image with Hough lines');
                    hold(ax,'on');
                    for k=1:numel(lines)
                        plot(ax,[lines(k).point1(1) lines(k).point2(1)]-1,[lines(k).point1(2) lines(k).point2(2)]-1, ...
                            'Color',[239 77 91]/255,'LineWidth',1.5);
                    end
                    hold(ax,'off');
                    caption.Text=sprintf('Canny edge feature with %d strongest Hough line peaks',numel(lines));
                    explanation='The Hough transform maps edge pixels into a parameter space of line angle and distance from the origin. Peaks in that accumulator represent strong collinear edge groups; a larger peak count accepts weaker lines.';
                else
                    hint='Each edge pixel votes for possible centres at each radius. Large images are reduced to 256 pixels first.';
                    largest=max(controls.radiusMin.Value+1,controls.radiusMax.Value);
                    [~,circles]=ImageProcessingFunctions.houghCircles(image,controls.radiusMin.Value,largest,controls.count.Value);
                    app.showImage(ax,image,'Original image with Hough circles');
                    hold(ax,'on');
                    theta=linspace(0,2*pi,120);
                    for k=1:size(circles,1)
                        plot(ax,circles(k,1)-1+circles(k,3)*cos(theta),circles(k,2)-1+circles(k,3)*sin(theta), ...
                            'Color',[239 77 91]/255,'LineWidth',1.5);
                    end
                    hold(ax,'off');
                    caption.Text=sprintf('Canny edges with %d strongest Hough circle peaks',size(circles,1));
                    explanation='Circle Hough detection adds radius to the accumulator dimensions: edge evidence votes for possible circle centers and radii. A narrow radius range is faster and more selective; a wider range is more general but can produce false positives.';
                end
                xlim(ax,[-0.5 size(image,2)-0.5]); ylim(ax,[-0.5 size(image,1)-0.5]);
                note.Text=sprintf('%s\n%s',note.Text,hint);
                theory.Text=sprintf('Segmentation theory\n\n%s',explanation);
            end

            function showRegions(mask)  % no-test-required: UI only
                delete(regionGrid.Children);
                if isempty(mask)
                    g.RowHeight(6:8)={0,0,0};
                    return
                end
                [labels,regions]=ImageProcessingFunctions.labelRegions(mask,minimum.Value);
                total=size(regions,1);
                hidden=max(labels(:))-total;
                pages=max(1,ceil(total/12));
                page.Value=min(page.Value,pages);
                page.Limits=[1 max(2,pages)];
                page.Enable=pages>1;
                regionInfo.Text=sprintf(['Segmented regions (page %d of %d)\nEach image highlights one group of ' ...
                    'edge-connected foreground pixels and dims everything else.\n%d regions, largest first | %d smaller regions hidden'], ...
                    page.Value,pages,total,hidden);
                shown=(page.Value-1)*12+1:min(page.Value*12,total);
                rows=ceil(numel(shown)/4);
                if total==0
                    regionInfo.Text=sprintf('%s\nNo regions to show. Lower the minimum size or the threshold.',regionInfo.Text);
                end
                g.RowHeight(6:8)={70,'fit',260*rows};
                if rows==0, return; end
                regionGrid.RowHeight=repmat({'1x'},1,rows);
                for k=1:numel(shown)
                    ax=uiaxes(regionGrid,'Tag','region');
                    ax.Layout.Row=ceil(k/4); ax.Layout.Column=mod(k-1,4)+1;
                    imagesc(ax,ImageProcessingFunctions.regionImage(app.Active,labels,regions(shown(k),1)),[0 1]);
                    axis(ax,'image','off'); colormap(ax,'gray');
                    title(ax,sprintf('Region %d: %d px',shown(k),regions(shown(k),2)));
                end
            end
        end
    end
end
