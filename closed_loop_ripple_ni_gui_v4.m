function closed_loop_ripple_ni_gui_v4(preset)
% CLOSED_LOOP_RIPPLE_NI_GUI_V4 Standalone closed-loop ripple acquisition.
% Usage: closed_loop_ripple_ni_gui_v4        % original V2 detector settings
%        closed_loop_ripple_ni_gui_v4('v3')  % original V3 detector settings
% Publication distribution: V4 removes the external replay utility; the
% original V2/V3 detection rules and default numerical settings are retained.
% All custom functions are included in this file. No external .m or .fig
% files are needed. Real acquisition requires compatible NI hardware.
% The trigger timestamps are signal-domain detection times, not measured
% AO onset times. The TTL trace is a callback-level command-state estimate,
% not a hardware-recorded TTL waveform. MATLAB timers are not hard real-time.
% Verify latency and pulse width with an independent hardware recording.
if nargin<1, preset='v2'; end
preset=validatestring(preset,{'v2','v3'});
%
% Requirements:
%   MATLAB R2020a or newer, Data Acquisition Toolbox, Signal Processing Toolbox, NI support package,
%   NI-DAQmx, and an NI device with voltage AI and AO subsystems.
%
% Safety:
%   AO is commanded low during setup, stop, errors, and GUI close.
%   Software cannot guarantee a low output after hardware/driver failure.  Stimulation
%   is possible only when "ARM stimulation" is checked before START.
%   Verify the AO waveform on an oscilloscope before connecting an animal.
%
% Files:
%   HDF5: separate /raw_lfp_V (native rate), /ripple_band_V (1250 Hz),
%         and /ttl_command_V (native rate) datasets.
%   DAT:  separate raw, ripple, and TTL float32 files, plus JSON sidecar.

% This program uses the modern DataAcquisition interface (daq("ni")).

S = defaults(preset);
R = resetRuntime();

fig = figure('Name',sprintf('NI closed-loop ripple V4 - %s detector preset',upper(preset)), ...
    'NumberTitle','off','Color',[.94 .94 .94],'Position',[60 50 1320 840], ...
    'MenuBar','none','ToolBar','figure','CloseRequestFcn',@closeGUI);
cp = uipanel(fig,'Title','Hardware and controls','Position',[.01 .01 .25 .98]);
pp = uipanel(fig,'Title','Live signals','Position',[.27 .01 .72 .98]);

y=.945; dy=.038;
uicontrol(cp,'Style','text','String','NI device','Units','normalized', ...
    'Position',[.04 y .28 .033],'HorizontalAlignment','left','BackgroundColor',[.94 .94 .94]);
popDevice=uicontrol(cp,'Style','popupmenu','String',{'<refresh devices>'}, ...
    'Units','normalized','Position',[.32 y .43 .038],'BackgroundColor','white');
btnRefresh=uicontrol(cp,'Style','pushbutton','String','Refresh', ...
    'Units','normalized','Position',[.77 y .19 .038],'Callback',@refreshDevices);
y=y-dy; txtAI=makeEdit('AI channel','ai0',y); y=y-dy;
txtAO=makeEdit('AO channel','ao0',y); y=y-dy;
txtFs=makeEdit('Sample rate (Hz)',num2str(S.Fs),y); y=y-dy;
txtChunk=makeEdit('Callback chunk (ms)',num2str(1000*S.chunkSec),y); y=y-dy;
txtLow=makeEdit('Ripple low (Hz)',num2str(S.rippleBand(1)),y); y=y-dy;
txtHigh=makeEdit('Ripple high (Hz)',num2str(S.rippleBand(2)),y); y=y-dy;
txtThresh=makeEdit('Onset RMS ratio',num2str(S.thresholdRatio),y); y=y-dy;
txtMin=makeEdit('Min detect (ms)',num2str(S.minDetectMs),y); y=y-dy;
txtBase=makeEdit('Long RMS window (s)',num2str(S.longRmsSec),y); y=y-dy;
txtCycles=makeEdit('Minimum cycles',num2str(S.minCycles),y); y=y-dy;
txtPulse=makeEdit('Pulse duration (s)',num2str(S.ttlPulseSec),y); y=y-dy;
txtRefrac=makeEdit('Refractory (s)',num2str(S.refractorySec),y); y=y-dy;
txtWin=makeEdit('Display window (s)',num2str(S.plotWindowSec),y); y=y-dy;

uicontrol(cp,'Style','text','String','File format','Units','normalized', ...
    'Position',[.04 y .43 .033],'HorizontalAlignment','left','BackgroundColor',[.94 .94 .94]);
popFormat=uicontrol(cp,'Style','popupmenu','String',{'HDF5 (.h5)','Binary (.dat)'}, ...
    'Units','normalized','Position',[.50 y .46 .038],'BackgroundColor','white'); y=y-dy;
txtFolder=makeEdit('Output folder',pwd,y); y=y-dy;
txtRecording=makeEdit('Recording name','recording',y); y=y-dy;
chkArm=uicontrol(cp,'Style','checkbox','String','ARM stimulation (real 0/5 V AO)', ...
    'Units','normalized','Position',[.04 y .92 .04],'Value',0, ...
    'BackgroundColor',[1 .86 .86],'FontWeight','bold'); y=y-.055;
btnStart=uicontrol(cp,'Style','pushbutton','String','START RECORDING', ...
    'Units','normalized','Position',[.05 y .90 .05],'FontWeight','bold', ...
    'BackgroundColor',[1 .90 .82],'Callback',@startRun); y=y-.055;
btnStop=uicontrol(cp,'Style','pushbutton','String','STOP / AO LOW', ...
    'Units','normalized','Position',[.05 y .90 .045],'FontWeight','bold', ...
    'Enable','off','Callback',@stopRun); y=y-.052;
lblStatus=uicontrol(cp,'Style','text','String','Idle','Units','normalized', ...
    'Position',[.04 y .92 .045],'HorizontalAlignment','left','BackgroundColor',[.94 .94 .94]); y=y-.045;
lblThreshold=uicontrol(cp,'Style','text','String','RMS ratio: warming up', ...
    'Units','normalized','Position',[.04 y .92 .035],'HorizontalAlignment','left','BackgroundColor',[.94 .94 .94]); y=y-.038;
lblTriggers=uicontrol(cp,'Style','text','String','Detected triggers: 0 | AO LOW', ...
    'Units','normalized','Position',[.04 y .92 .038],'HorizontalAlignment','left', ...
    'BackgroundColor',[1 1 .78],'ForegroundColor',[.05 .15 .65],'FontWeight','bold'); y=y-.04;
logBox=uicontrol(cp,'Style','listbox','String',{'Session log'},'Units','normalized', ...
    'Position',[.04 .012 .92 max(.05,y-.025)]);

axRaw=axes(pp,'Position',[.08 .70 .88 .24]); rawLine=plot(axRaw,nan,nan,'k'); grid(axRaw,'on'); title(axRaw,'Raw AI'); ylabel(axRaw,'V');
axRipple=axes(pp,'Position',[.08 .39 .88 .24]); rippleLine=plot(axRipple,nan,nan,'b'); grid(axRipple,'on'); title(axRipple,'Ripple band (1250 Hz)'); ylabel(axRipple,'V');
axTTL=axes(pp,'Position',[.08 .08 .88 .24]); ttlLine=plot(axTTL,nan,nan,'r'); grid(axTTL,'on'); title(axTTL,'AO command state (callback estimate)'); ylabel(axTTL,'V'); xlabel(axTTL,'Time (s)'); ylim(axTTL,[-.5 5.5]);

refreshDevices();

    function startRun(~,~)
        if R.running, return; end
        try
            readSettings(); validateSettings();
            if ~isfolder(S.outputFolder), mkdir(S.outputFolder); end
            ids=get(popDevice,'UserData');
            if isempty(ids), error('No NI device is available. Click Refresh after checking NI-DAQmx and cabling.'); end
            S.deviceID=ids{popDevice.Value};
            R=resetRuntime(); R.running=true; R.armed=logical(chkArm.Value);
            R.decimation=round(S.Fs/S.rippleFs);
            antiAliasHz=min(0.8*(S.rippleFs/2),0.9*(S.Fs/2));
            [R.bAnti,R.aAnti]=butter(8,antiAliasHz/(S.Fs/2),'low');
            R.ziAnti=zeros(max(numel(R.aAnti),numel(R.bAnti))-1,1);
            [R.bRipple,R.aRipple]=butter(4,S.rippleBand/(S.rippleFs/2),'bandpass');
            R.ziRipple=zeros(max(numel(R.aRipple),numel(R.bRipple))-1,1);
            [R.bHF,R.aHF]=butter(4,S.artifactBand/(S.rippleFs/2),'bandpass');
            R.ziHF=zeros(max(numel(R.aHF),numel(R.bHF))-1,1);
            R.shortN=max(2,round(S.shortRmsMs*S.rippleFs/1000));
            R.longN=max(R.shortN+1,round(S.longRmsSec*S.rippleFs));
            R.bShort=ones(R.shortN,1)/R.shortN;
            R.bLong=ones(R.longN,1)/R.longN;
            R.ziShort=zeros(R.shortN-1,1);
            R.ziLong=zeros(R.longN-1,1);
            R.ziHFShort=zeros(R.shortN-1,1);
            R.ziHFLong=zeros(R.longN-1,1);
            R.artifactHoldN=max(1,round(S.artifactHoldMs*S.rippleFs/1000));
            R.gapToleranceN=max(0,round(S.gapToleranceMs*S.rippleFs/1000));
            R.maxDurationN=max(1,round(S.maxDurationMs*S.rippleFs/1000));
            R.plotMaxRaw=max(1,round(S.plotWindowSec*S.Fs));
            R.plotMaxRipple=max(1,round(S.plotWindowSec*S.rippleFs));
            openRecording();

            % Separate interfaces allow on-demand AO writes while AI runs continuously.
            R.ao=daq("ni"); addoutput(R.ao,S.deviceID,S.aoChannel,"Voltage");
            write(R.ao,S.outputLow); R.ttlValue=S.outputLow;
            R.ai=daq("ni"); ch=addinput(R.ai,S.deviceID,S.aiChannel,"Voltage"); %#ok<NASGU>
            R.ai.Rate=S.Fs;
            if abs(R.ai.Rate-S.Fs)>1e-6, error('NI hardware did not accept the requested sampling rate.'); end
            % Many NI devices require at least 1000 scans per background
            % callback at this rate. The detector processes each received block
            % sample by sample after the callback is delivered.
            requestedScans=max(2,round(S.chunkSec*S.Fs));
            R.ai.ScansAvailableFcnCount=max(S.minCallbackScans,requestedScans);
            R.ai.ScansAvailableFcn=@dataAvailable;
            R.ai.ErrorOccurredFcn=@daqError;

            setControls(false); lblTriggers.String='Detected triggers: 0 | AO LOW';
            lblThreshold.String='RMS ratio: warming up';
            if R.armed
                addLog('WARNING: stimulation ARMED. AO has been commanded LOW.');
            else
                addLog('Acquisition only: stimulation is DISARMED.');
            end
            addLog(sprintf('Connected %s, AI %s, AO %s, raw %.0f Hz; ripple %.0f Hz.', ...
                S.deviceID,S.aiChannel,S.aoChannel,S.Fs,S.rippleFs));
            addLog(sprintf(['Detector: onset %.2f, confirm %.2f, %.0f-%.0f ms, ' ...
                '<=%.0f-ms gaps, >=%d cycles; HF veto %.1f and selectivity %.2f.'], ...
                S.thresholdRatio,S.confirmRatio,S.minDetectMs,S.maxDurationMs, ...
                S.gapToleranceMs,S.minCycles,S.artifactRatioThreshold,S.minSelectivity));
            if R.ai.ScansAvailableFcnCount>requestedScans
                addLog(sprintf(['NI callback uses %d scans (%.1f ms hardware transfer); ' ...
                    'requested callback interval %.1f ms.'],R.ai.ScansAvailableFcnCount, ...
                    1000*R.ai.ScansAvailableFcnCount/S.Fs,1000*S.chunkSec));
            end
            lblStatus.String=sprintf('Adaptive RMS warm-up (%.1f s)...',S.longRmsSec);
            start(R.ai,"Continuous");
        catch ME
            writeErrorReport(ME); emergencyStop(); closeRecording(); R.running=false; setControls(true);
            lblStatus.String=['ERROR: ' ME.message]; addLog(['ERROR: ' ME.message]);
            disp(getReport(ME,'extended'));
        end
    end

    function dataAvailable(src,~)
        if ~R.running, return; end
        try
            n=double(src.NumScansAvailable);
            if n<1, return; end
            [x,ts]=read(src,n,"OutputFormat","Matrix");
            raw=double(x(:,1));
            [antiAliased,R.ziAnti]=filter(R.bAnti,R.aAnti,raw,R.ziAnti);
            if isempty(ts)
                t=(R.samples+(0:numel(raw)-1)')/S.Fs;
            else
                t=R.samples/S.Fs+double(ts(:)-ts(1));
            end
            % Stream-safe integer decimation. The global sample index keeps
            % the phase continuous when a callback length is not divisible by D.
            firstDecimated=mod(-R.samples,R.decimation)+1;
            decimIdx=firstDecimated:R.decimation:numel(raw);
            downsampled=antiAliased(decimIdx);
            tRipple=t(decimIdx);
            [rip,R.ziRipple]=filter(R.bRipple,R.aRipple,downsampled,R.ziRipple);
            [hfArtifact,R.ziHF]=filter(R.bHF,R.aHF,downsampled,R.ziHF);

            % Published-style adaptive detector: 8-ms RMS divided by a
            % continuously updated 2-s RMS. It requires no mean/SD baseline.
            ripplePower=rip.^2;
            [shortPower,R.ziShort]=filter(R.bShort,1,ripplePower,R.ziShort);
            [longPower,R.ziLong]=filter(R.bLong,1,ripplePower,R.ziLong);
            rmsRatio=sqrt(shortPower./max(longPower,eps));
            hfPower=hfArtifact.^2;
            [hfShortPower,R.ziHFShort]=filter(R.bShort,1,hfPower,R.ziHFShort);
            [hfLongPower,R.ziHFLong]=filter(R.bLong,1,hfPower,R.ziHFLong);
            hfRatio=sqrt(hfShortPower./max(hfLongPower,eps));
            selectivity=rmsRatio./max(hfRatio,1);
            ttl=zeros(numel(raw),1);
            minSamples=max(1,round(S.minDetectMs*S.rippleFs/1000));
            for k=1:numel(rip)
                globalRippleSample=R.rippleSamples+k;
                if globalRippleSample>=R.longN
                    if ~R.calibrated
                        R.calibrated=true; lblStatus.String='Running adaptive detector';
                        addLog(sprintf('Adaptive RMS ready: %.1f-ms / %.1f-s ratio, threshold %.2f.', ...
                            S.shortRmsMs,S.longRmsSec,S.thresholdRatio));
                    end
                    % A large physiological ripple can contain some energy in
                    % the 300-500 Hz band. Do not veto on HF amplitude alone:
                    % reject only when that activity is broadband-dominant.
                    % This preserves high-amplitude, ripple-selective events
                    % while retaining protection against sharp transients.
                    sharpDominant=hfRatio(k)>=S.artifactRatioThreshold && ...
                        selectivity(k)<S.minSelectivity;
                    if sharpDominant
                        if R.artifactHold==0, R.rejectedSharpCount=R.rejectedSharpCount+1; end
                        R.artifactHold=R.artifactHoldN;
                        resetCandidate();
                    elseif R.artifactHold>0
                        R.artifactHold=R.artifactHold-1;
                        resetCandidate();
                    else
                        if ~R.candidateActive
                            if rmsRatio(k)>=S.thresholdRatio
                                R.candidateActive=true;
                                R.aboveSamples=0; R.evidenceSamples=0; R.gapSamples=0;
                                R.candidateCycles=0;
                                R.candidatePeakRatio=0; R.candidateSelectivitySum=0;
                            end
                        end

                        if R.candidateActive
                            % Buzcode-style hysteresis with a short dropout grace
                            % period. Ripple power is often discontinuous, so a
                            % brief dip below the boundary threshold does not split
                            % or discard an otherwise valid event.
                            R.aboveSamples=R.aboveSamples+1;
                            if rmsRatio(k)>=S.endRatio
                                R.evidenceSamples=R.evidenceSamples+1;
                                R.gapSamples=0;
                            else
                                R.gapSamples=R.gapSamples+1;
                            end
                            R.candidatePeakRatio=max(R.candidatePeakRatio,rmsRatio(k));
                            R.candidateSelectivitySum=R.candidateSelectivitySum+selectivity(k);
                            if R.prevRipple<=0 && rip(k)>0
                                R.candidateCycles=R.candidateCycles+1;
                            end
                            meanSelectivity=R.candidateSelectivitySum/R.aboveSamples;
                            qualifies=R.evidenceSamples>=minSamples && ...
                                R.candidateCycles>=S.minCycles && ...
                                R.candidatePeakRatio>=S.confirmRatio && ...
                                meanSelectivity>=S.minSelectivity;
                            if qualifies
                                nowSec=tRipple(k);
                                if nowSec-R.lastTrigger>=S.refractorySec
                                    R.triggerCount=R.triggerCount+1; R.lastTrigger=nowSec;
                                    appendTrigger(nowSec);
                                    if R.armed && R.ttlValue==S.outputLow, stimulusHigh(); end
                                    addLog(sprintf(['Ripple %d at %.6f s; peak ratio %.2f, ' ...
                                        'selectivity %.2f, cycles %d.'],R.triggerCount,nowSec, ...
                                        R.candidatePeakRatio,meanSelectivity,R.candidateCycles));
                                    lblTriggers.String=sprintf('Detected triggers: %d | AO %s', ...
                                        R.triggerCount,ternary(R.ttlValue>0,'HIGH','LOW'));
                                else
                                    R.refractorySuppressedCount=R.refractorySuppressedCount+1;
                                    addLog(sprintf(['Valid ripple at %.6f s suppressed by refractory ' ...
                                        '(%.0f ms remaining).'],nowSec,1000*max(0, ...
                                        S.refractorySec-(nowSec-R.lastTrigger))));
                                end
                                resetCandidate();
                            elseif R.gapSamples>R.gapToleranceN || ...
                                    R.aboveSamples>R.maxDurationN
                                resetCandidate();
                            end
                        end
                    end
                else
                    resetCandidate();
                end
                R.prevRipple=rip(k);
            end
            ttl(:)=R.ttlValue;

            if R.calibrated && ~isempty(rmsRatio)
                lblThreshold.String=sprintf('Ratio %.2f | select %.2f | sharp rejects %d', ...
                    rmsRatio(end),selectivity(end),R.rejectedSharpCount);
            else
                warmSec=min(S.longRmsSec,(R.rippleSamples+numel(rip))/S.rippleFs);
                lblThreshold.String=sprintf('RMS ratio warm-up: %.1f / %.1f s',warmSec,S.longRmsSec);
            end

            appendRecording(single(raw),single(rip),single(rmsRatio), ...
                single(hfRatio),single(selectivity),single(ttl));
            R.samples=R.samples+numel(raw);
            R.rippleSamples=R.rippleSamples+numel(rip);
            updatePlots(t,raw,tRipple,rip,ttl);
        catch ME
            addLog(['DAQ callback error: ' ME.message]); lblStatus.String=['ERROR: ' ME.message];
            disp(getReport(ME,'extended')); writeErrorReport(ME);
            emergencyStop(); closeRecording(); R.running=false; setControls(true);
        end
    end

    function resetCandidate()
        R.candidateActive=false;
        R.aboveSamples=0;
        R.evidenceSamples=0;
        R.gapSamples=0;
        R.candidateCycles=0;
        R.candidatePeakRatio=0;
        R.candidateSelectivitySum=0;
    end

    function stimulusHigh()
        write(R.ao,S.outputHigh); R.ttlValue=S.outputHigh;
        if ~isempty(R.pulseTimer) && isvalid(R.pulseTimer), stop(R.pulseTimer); delete(R.pulseTimer); end
        R.pulseTimer=timer('ExecutionMode','singleShot','StartDelay',S.ttlPulseSec, ...
            'TimerFcn',@(~,~)stimulusLow(),'ErrorFcn',@(~,e)timerError(e));
        start(R.pulseTimer);
    end

    function stimulusLow()
        try
            if ~isempty(R.ao), write(R.ao,S.outputLow); end
        catch ME
            addLog(['Could not command AO low: ' ME.message]);
            rethrow(ME);
        end
        R.ttlValue=S.outputLow;
        if ishandle(lblTriggers), lblTriggers.String=sprintf('Detected triggers: %d | AO LOW',R.triggerCount); end
    end

    function timerError(e)
        try, ME=e.Data; msg=ME.Message; catch, ME=MException('ClosedLoop:Timer','Pulse timer error'); msg=ME.message; end
        R.running=false; addLog(['Pulse timer error: ' msg]); writeErrorReport(ME);
        emergencyStop(); try, closeRecording(); catch, end; setControls(true);
    end

    function stopRun(~,~)
        if R.stopping, return; end
        R.stopping=true;
        R.running=false;                 % latch immediately; queued callbacks return
        btnStop.Enable='off';
        lblStatus.String='Stopping NI; commanding AO LOW...'; drawnow nocallbacks;
        emergencyStop();
        lblStatus.String='Saving final buffered data...'; drawnow nocallbacks;
        saveError=[];
        try
            closeRecording();
        catch ME
            saveError=ME; writeErrorReport(ME); disp(getReport(ME,'extended'));
        end
        R.stopping=false; setControls(true);
        if isempty(saveError)
            lblStatus.String='Stopped; AO low requested; data closed'; addLog('Stopped; final data flushed.');
        else
            lblStatus.String=['STOPPED; SAVE ERROR: ' saveError.message];
            addLog(['Final save error: ' saveError.message]);
        end
        drawnow;
    end

    function emergencyStop()
        try, if ~isempty(R.pulseTimer)&&isvalid(R.pulseTimer), stop(R.pulseTimer); delete(R.pulseTimer); end, catch, end
        try, if ~isempty(R.ao), write(R.ao,S.outputLow); end, catch ME, warning('AO low command failed: %s',ME.message); end
        R.ttlValue=S.outputLow;
        if ishandle(lblTriggers), lblTriggers.String=sprintf('Detected triggers: %d | AO LOW',R.triggerCount); end
        try, if ~isempty(R.ai), stop(R.ai); end, catch, end
    end

    function daqError(~,evt)
        try, msg=evt.Error.Message; writeErrorReport(evt.Error); catch, msg='Unknown DAQ error'; end
        R.running=false;
        addLog(['NI-DAQ error: ' msg]); lblStatus.String=['NI-DAQ ERROR: ' msg];
        emergencyStop(); try, closeRecording(); catch ME, writeErrorReport(ME); end; setControls(true);
    end

    function refreshDevices(~,~)
        try
            if exist('daqlist','file')~=2, error('Data Acquisition Toolbox is not installed.'); end
            d=daqlist("ni"); ids={}; names={};
            for k=1:height(d)
                id=char(string(d.DeviceID(k))); ids{end+1}=id; %#ok<AGROW>
                names{end+1}=sprintf('%s - %s',id,char(string(d.Model(k)))); %#ok<AGROW>
            end
            if isempty(ids), names={'<no NI devices found>'}; end
            popDevice.String=names; popDevice.Value=1; popDevice.UserData=ids;
            addLog(sprintf('NI device scan found %d device(s).',numel(ids)));
        catch ME
            popDevice.String={'<NI scan failed>'}; popDevice.UserData={};
            addLog(['Device scan failed: ' ME.message]);
        end
    end

    function openRecording()
        stamp=datestr(now,'yyyymmdd_HHMMSS');
        stem=[S.recordingName '_' stamp];
        if popFormat.Value==1
            R.format='h5'; R.file=fullfile(S.outputFolder,[stem '.h5']);
            h5create(R.file,'/raw_lfp_V',[1 Inf],'ChunkSize',[1 max(1024,round(S.Fs*S.chunkSec))], ...
                'Datatype','single','Deflate',1);
            h5create(R.file,'/ripple_band_V',[1 Inf],'ChunkSize',[1 max(128,round(S.rippleFs*S.chunkSec))], ...
                'Datatype','single','Deflate',1);
            h5create(R.file,'/ripple_rms_ratio',[1 Inf],'ChunkSize',[1 max(128,round(S.rippleFs*S.chunkSec))], ...
                'Datatype','single','Deflate',1);
            h5create(R.file,'/artifact_hf_ratio',[1 Inf],'ChunkSize',[1 max(128,round(S.rippleFs*S.chunkSec))], ...
                'Datatype','single','Deflate',1);
            h5create(R.file,'/ripple_selectivity',[1 Inf],'ChunkSize',[1 max(128,round(S.rippleFs*S.chunkSec))], ...
                'Datatype','single','Deflate',1);
            h5create(R.file,'/ttl_command_V',[1 Inf],'ChunkSize',[1 max(1024,round(S.Fs*S.chunkSec))], ...
                'Datatype','single','Deflate',1);
            h5create(R.file,'/events/triggers_sec',[1 Inf],'ChunkSize',[1 128],'Datatype','double');
            h5writeatt(R.file,'/','raw_sample_rate_hz',S.Fs);
            h5writeatt(R.file,'/','ripple_sample_rate_hz',S.rippleFs);
            h5writeatt(R.file,'/','ttl_sample_rate_hz',S.Fs);
            h5writeatt(R.file,'/','ripple_processing',sprintf(['8th-order anti-alias lowpass, integer decimation, ' ...
                '4th-order %.0f-%.0f Hz bandpass, %.1f-ms/%.1f-s adaptive RMS ratio, ' ...
                '%.0f-%.0f Hz broadband veto, %.1f-ms gap tolerance, and morphology guard'], ...
                S.rippleBand(1),S.rippleBand(2),S.shortRmsMs,S.longRmsSec, ...
                S.artifactBand(1),S.artifactBand(2),S.gapToleranceMs));
            h5writeatt(R.file,'/','detector_version',sprintf('V4 distribution; %s morphology-guarded adaptive detector',upper(preset)));
            h5writeatt(R.file,'/','device_id',S.deviceID); h5writeatt(R.file,'/','ai_channel',S.aiChannel); h5writeatt(R.file,'/','ao_channel',S.aoChannel);
            h5writeatt(R.file,'/','started_local',datestr(now,30)); h5writeatt(R.file,'/','stimulation_armed',uint8(R.armed));
        else
            R.format='dat'; R.file=fullfile(S.outputFolder,[stem '.dat']);
            R.rippleFile=fullfile(S.outputFolder,[stem '_ripple_1250Hz.dat']);
            R.ratioFile=fullfile(S.outputFolder,[stem '_rms_ratio_1250Hz.dat']);
            R.hfRatioFile=fullfile(S.outputFolder,[stem '_artifact_hf_ratio_1250Hz.dat']);
            R.selectivityFile=fullfile(S.outputFolder,[stem '_selectivity_1250Hz.dat']);
            R.ttlFile=fullfile(S.outputFolder,[stem '_ttl.dat']);
            [R.fidRaw,msg]=fopen(R.file,'Wb','ieee-le'); if R.fidRaw<0, error('Cannot create raw DAT: %s',msg); end
            [R.fidRipple,msg]=fopen(R.rippleFile,'Wb','ieee-le'); if R.fidRipple<0, error('Cannot create ripple DAT: %s',msg); end
            [R.fidRatio,msg]=fopen(R.ratioFile,'Wb','ieee-le'); if R.fidRatio<0, error('Cannot create ratio DAT: %s',msg); end
            [R.fidHFRatio,msg]=fopen(R.hfRatioFile,'Wb','ieee-le'); if R.fidHFRatio<0, error('Cannot create HF ratio DAT: %s',msg); end
            [R.fidSelectivity,msg]=fopen(R.selectivityFile,'Wb','ieee-le'); if R.fidSelectivity<0, error('Cannot create selectivity DAT: %s',msg); end
            [R.fidTTL,msg]=fopen(R.ttlFile,'Wb','ieee-le'); if R.fidTTL<0, error('Cannot create TTL DAT: %s',msg); end
            initialMeta.status='recording_in_progress'; initialMeta.started_local=datestr(now,30);
            initialMeta.file_format='separate little-endian float32 streams';
            initialMeta.streams.raw_lfp_V=struct('file',R.file,'sample_rate_hz',S.Fs);
            initialMeta.streams.ripple_band_V=struct('file',R.rippleFile,'sample_rate_hz',S.rippleFs);
            initialMeta.streams.ripple_rms_ratio=struct('file',R.ratioFile,'sample_rate_hz',S.rippleFs);
            initialMeta.streams.artifact_hf_ratio=struct('file',R.hfRatioFile,'sample_rate_hz',S.rippleFs);
            initialMeta.streams.ripple_selectivity=struct('file',R.selectivityFile,'sample_rate_hz',S.rippleFs);
            initialMeta.streams.ttl_command_V=struct('file',R.ttlFile,'sample_rate_hz',S.Fs);
            initialMeta.parameters=S;
            f=fopen([R.file '.json'],'w');
            if f<0, error('Cannot create DAT metadata sidecar.'); end
            fwrite(f,jsonencode(initialMeta,'PrettyPrint',true),'char'); fclose(f);
        end
        addLog(['Recording: ' R.file]);
    end

    function appendRecording(raw,rip,ratio,hfRatio,selectivity,ttl)
        R.pendingRaw=[R.pendingRaw;raw];
        R.pendingRipple=[R.pendingRipple;rip];
        R.pendingRatio=[R.pendingRatio;ratio];
        R.pendingHFRatio=[R.pendingHFRatio;hfRatio];
        R.pendingSelectivity=[R.pendingSelectivity;selectivity];
        R.pendingTTL=[R.pendingTTL;ttl];
        if numel(R.pendingRaw)>=S.saveFlushSec*S.Fs
            flushRecording();
        end
    end

    function flushRecording()
        if isempty(R.pendingRaw), return; end
        raw=R.pendingRaw; rip=R.pendingRipple; ratio=R.pendingRatio;
        hfRatio=R.pendingHFRatio; selectivity=R.pendingSelectivity; ttl=R.pendingTTL;
        if strcmp(R.format,'h5')
            h5write(R.file,'/raw_lfp_V',raw',[1 R.writtenRaw+1],[1 numel(raw)]);
            h5write(R.file,'/ripple_band_V',rip',[1 R.writtenRipple+1],[1 numel(rip)]);
            h5write(R.file,'/ripple_rms_ratio',ratio',[1 R.writtenRipple+1],[1 numel(ratio)]);
            h5write(R.file,'/artifact_hf_ratio',hfRatio',[1 R.writtenRipple+1],[1 numel(hfRatio)]);
            h5write(R.file,'/ripple_selectivity',selectivity',[1 R.writtenRipple+1],[1 numel(selectivity)]);
            h5write(R.file,'/ttl_command_V',ttl',[1 R.writtenRaw+1],[1 numel(ttl)]);
        else
            if fwrite(R.fidRaw,raw,'single')~=numel(raw), error('Incomplete raw DAT write (disk full?).'); end
            if fwrite(R.fidRipple,rip,'single')~=numel(rip), error('Incomplete ripple DAT write (disk full?).'); end
            if fwrite(R.fidRatio,ratio,'single')~=numel(ratio), error('Incomplete ratio DAT write (disk full?).'); end
            if fwrite(R.fidHFRatio,hfRatio,'single')~=numel(hfRatio), error('Incomplete HF ratio DAT write (disk full?).'); end
            if fwrite(R.fidSelectivity,selectivity,'single')~=numel(selectivity), error('Incomplete selectivity DAT write (disk full?).'); end
            if fwrite(R.fidTTL,ttl,'single')~=numel(ttl), error('Incomplete TTL DAT write (disk full?).'); end
        end
        R.writtenRaw=R.writtenRaw+numel(raw);
        R.writtenRipple=R.writtenRipple+numel(rip);
        R.pendingRaw=single([]); R.pendingRipple=single([]);
        R.pendingRatio=single([]); R.pendingHFRatio=single([]);
        R.pendingSelectivity=single([]); R.pendingTTL=single([]);
    end

    function appendTrigger(t)
        R.triggerTimes(end+1,1)=t;
        if strcmp(R.format,'h5'), h5write(R.file,'/events/triggers_sec',t,[1 R.triggerCount],[1 1]); end
    end

    function closeRecording()
        if ~isempty(R.file)
            try
                flushRecording();
            catch ME
                warning('ClosedLoop:FinalFlush','Final recording flush failed: %s',ME.message);
                writeErrorReport(ME);
            end
        end
        if R.fidRaw>=0, fclose(R.fidRaw); R.fidRaw=-1; end
        if R.fidRipple>=0, fclose(R.fidRipple); R.fidRipple=-1; end
        if R.fidRatio>=0, fclose(R.fidRatio); R.fidRatio=-1; end
        if R.fidHFRatio>=0, fclose(R.fidHFRatio); R.fidHFRatio=-1; end
        if R.fidSelectivity>=0, fclose(R.fidSelectivity); R.fidSelectivity=-1; end
        if R.fidTTL>=0, fclose(R.fidTTL); R.fidTTL=-1; end
        if strcmp(R.format,'h5') && ~isempty(R.file) && isfile(R.file)
            try
                h5writeatt(R.file,'/','raw_samples_written',uint64(R.writtenRaw));
                h5writeatt(R.file,'/','ripple_samples_written',uint64(R.writtenRipple));
                h5writeatt(R.file,'/','trigger_count',uint64(R.triggerCount));
                h5writeatt(R.file,'/','stopped_local',datestr(now,30));
                h5writeatt(R.file,'/','parameters_json',jsonencode(S));
            catch ME
                warning('ClosedLoop:H5Metadata','%s',ME.message);
            end
        end
        if strcmp(R.format,'dat') && ~isempty(R.file)
            meta.status='closed_cleanly';
            meta.file_format='separate little-endian float32 streams';
            meta.streams.raw_lfp_V=struct('file',R.file,'sample_rate_hz',S.Fs,'samples',R.writtenRaw);
            meta.streams.ripple_band_V=struct('file',R.rippleFile,'sample_rate_hz',S.rippleFs,'samples',R.writtenRipple);
            meta.streams.ripple_rms_ratio=struct('file',R.ratioFile,'sample_rate_hz',S.rippleFs,'samples',R.writtenRipple);
            meta.streams.artifact_hf_ratio=struct('file',R.hfRatioFile,'sample_rate_hz',S.rippleFs,'samples',R.writtenRipple);
            meta.streams.ripple_selectivity=struct('file',R.selectivityFile,'sample_rate_hz',S.rippleFs,'samples',R.writtenRipple);
            meta.streams.ttl_command_V=struct('file',R.ttlFile,'sample_rate_hz',S.Fs,'samples',R.writtenRaw);
            meta.device_id=S.deviceID;
            meta.ai_channel=S.aiChannel; meta.ao_channel=S.aoChannel; meta.stimulation_armed=R.armed;
            meta.trigger_times_sec=R.triggerTimes; meta.parameters=S;
            try
                side=[R.file '.json']; f=fopen(side,'w'); if f>=0, fwrite(f,jsonencode(meta,'PrettyPrint',true),'char'); fclose(f); end
            catch ME, warning('ClosedLoop:DATMetadata','%s',ME.message); end
        end
        R.file=''; R.format='';
    end

    function writeErrorReport(ME)
        try
            if isempty(R.file), base=fullfile(S.outputFolder,S.recordingName); else, base=R.file; end
            f=fopen([base '.error.txt'],'w');
            if f>=0, fwrite(f,getReport(ME,'extended','hyperlinks','off'),'char'); fclose(f); end
        catch
        end
    end

    function updatePlots(tRaw,raw,tRipple,rip,ttl)
        R.trawbuf=[R.trawbuf;tRaw]; R.rawbuf=[R.rawbuf;raw]; R.ttlbuf=[R.ttlbuf;ttl];
        R.tripbuf=[R.tripbuf;tRipple]; R.ripbuf=[R.ripbuf;rip];
        if numel(R.trawbuf)>R.plotMaxRaw
            q=numel(R.trawbuf)-R.plotMaxRaw+1:numel(R.trawbuf);
            R.trawbuf=R.trawbuf(q); R.rawbuf=R.rawbuf(q); R.ttlbuf=R.ttlbuf(q);
        end
        if numel(R.tripbuf)>R.plotMaxRipple
            q=numel(R.tripbuf)-R.plotMaxRipple+1:numel(R.tripbuf);
            R.tripbuf=R.tripbuf(q); R.ripbuf=R.ripbuf(q);
        end
        rawLine.XData=R.trawbuf; rawLine.YData=R.rawbuf;
        rippleLine.XData=R.tripbuf; rippleLine.YData=R.ripbuf;
        ttlLine.XData=R.trawbuf; ttlLine.YData=R.ttlbuf;
        if ~isempty(R.trawbuf), xl=[max(0,R.trawbuf(end)-S.plotWindowSec) max(S.plotWindowSec,R.trawbuf(end))]; xlim(axRaw,xl); xlim(axRipple,xl); xlim(axTTL,xl); end
        drawnow limitrate nocallbacks;
    end

    function readSettings()
        S.Fs=str2double(txtFs.String); S.chunkSec=str2double(txtChunk.String)/1000;
        S.rippleBand=[str2double(txtLow.String) str2double(txtHigh.String)]; S.thresholdRatio=str2double(txtThresh.String);
        S.minDetectMs=str2double(txtMin.String); S.longRmsSec=str2double(txtBase.String); S.minCycles=str2double(txtCycles.String);
        S.ttlPulseSec=str2double(txtPulse.String);
        S.refractorySec=str2double(txtRefrac.String); S.plotWindowSec=str2double(txtWin.String);
        S.aiChannel=strtrim(txtAI.String); S.aoChannel=strtrim(txtAO.String); S.outputFolder=strtrim(txtFolder.String);
        S.recordingName=regexprep(strtrim(txtRecording.String),'[^A-Za-z0-9_-]','_');
    end

    function validateSettings()
        v=[S.Fs S.rippleFs S.chunkSec S.rippleBand S.artifactBand S.thresholdRatio ...
            S.confirmRatio S.endRatio S.shortRmsMs S.longRmsSec S.minDetectMs ...
            S.maxDurationMs S.gapToleranceMs S.minCycles S.artifactRatioThreshold S.minSelectivity S.artifactHoldMs ...
            S.ttlPulseSec S.refractorySec S.plotWindowSec];
        if any(~isfinite(v)), error('All numeric settings must be finite.'); end
        if S.rippleFs<=2*S.rippleBand(2)||S.rippleBand(1)<=0||S.rippleBand(1)>=S.rippleBand(2), error('Ripple band must be ordered and below the 1250-Hz stream Nyquist frequency.'); end
        if S.Fs<=S.rippleFs || abs(S.Fs/S.rippleFs-round(S.Fs/S.rippleFs))>1e-12
            error('Raw sample rate must be an integer multiple of the 1250-Hz ripple rate (20000 Hz is supported).');
        end
        if S.chunkSec<=0||S.chunkSec>.1, error('Callback chunk must be >0 and <=100 ms.'); end
        if S.longRmsSec<=0||S.shortRmsMs<=0||S.minDetectMs<=0||S.ttlPulseSec<=0, error('RMS windows, detection, and pulse durations must be positive.'); end
        if S.maxDurationMs<=S.minDetectMs, error('Maximum ripple duration must exceed minimum detection duration.'); end
        if S.gapToleranceMs<0||S.gapToleranceMs>=S.maxDurationMs, error('Gap tolerance must be nonnegative and shorter than maximum ripple duration.'); end
        if S.thresholdRatio<=1, error('RMS ratio threshold must be greater than 1.'); end
        if S.endRatio>=S.thresholdRatio||S.endRatio<=0, error('End ratio must be positive and lower than onset ratio.'); end
        if S.confirmRatio<S.thresholdRatio, error('Confirm ratio must be at least the onset ratio.'); end
        if S.artifactBand(1)<=S.rippleBand(2)||S.artifactBand(2)>=S.rippleFs/2
            error('Artifact band must be above the ripple band and below Nyquist.');
        end
        if S.artifactRatioThreshold<=1||S.minSelectivity<=1, error('Artifact ratio and selectivity thresholds must exceed 1.'); end
        if S.minCycles<1||S.minCycles~=round(S.minCycles), error('Minimum cycles must be a positive integer.'); end
        if S.refractorySec<S.ttlPulseSec, error('Refractory duration must be at least pulse duration.'); end
        if isempty(S.aiChannel)||isempty(S.aoChannel)||isempty(S.outputFolder)||isempty(S.recordingName), error('Channels, output folder, and recording name are required.'); end
    end

    function setControls(idle)
        if idle, a='on'; b='off'; else, a='off'; b='on'; end
        btnStart.Enable=a; btnStop.Enable=b; btnRefresh.Enable=a; popDevice.Enable=a; chkArm.Enable=a;
    end

    function closeGUI(~,~)
        R.running=false; emergencyStop(); closeRecording(); R.running=false; try, delete(fig); catch, end
    end

    function h=makeEdit(label,value,ypos)
        uicontrol(cp,'Style','text','String',label,'Units','normalized','Position',[.04 ypos .44 .033], ...
            'HorizontalAlignment','left','BackgroundColor',[.94 .94 .94]);
        h=uicontrol(cp,'Style','edit','String',value,'Units','normalized','Position',[.50 ypos .46 .038],'BackgroundColor','white');
    end

    function addLog(msg)
        if ~exist('logBox','var')||~ishandle(logBox), return; end
        old=logBox.String; if ischar(old), old={old}; end
        logBox.String=[old;{sprintf('[%s] %s',datestr(now,'HH:MM:SS'),msg)}]; logBox.Value=numel(logBox.String); drawnow limitrate nocallbacks;
    end

end

function S=defaults(preset)
S.Fs=20000; S.rippleFs=1250; S.chunkSec=.005; S.plotWindowSec=5; S.rippleBand=[100 250];
S.shortRmsMs=8; S.longRmsSec=2; S.thresholdRatio=1.6; S.confirmRatio=2.0; S.endRatio=1.2;
S.minDetectMs=20; S.maxDurationMs=200; S.gapToleranceMs=10; S.minCycles=3;
S.artifactBand=[300 500]; S.artifactRatioThreshold=3.0; S.minSelectivity=1.4; S.artifactHoldMs=5;
S.ttlPulseSec=.1; S.refractorySec=.2;
if strcmpi(preset,'v3')
    % Offline-replay-selected sensitivity preset. Compared with V2 this
    % accepts shorter/discontinuous ripples and softens the same-channel HF
    % veto while retaining peak, cycle, duration, and selectivity guards.
    S.thresholdRatio=1.45; S.confirmRatio=1.8; S.endRatio=1.15;
    S.minDetectMs=15; S.maxDurationMs=200; S.gapToleranceMs=12; S.minCycles=2;
    S.artifactRatioThreshold=4.0; S.minSelectivity=1.2; S.artifactHoldMs=3;
    S.refractorySec=.15;
end
S.outputLow=0; S.outputHigh=5; S.deviceID=''; S.aiChannel='ai0'; S.aoChannel='ao0'; S.outputFolder=pwd; S.recordingName='recording_v4';
S.minCallbackScans=1000;
S.saveFlushSec=1;
end

function R=resetRuntime()
R.running=false; R.stopping=false; R.armed=false; R.ai=[]; R.ao=[]; R.pulseTimer=[];
R.bAnti=[]; R.aAnti=[]; R.ziAnti=[]; R.bRipple=[]; R.aRipple=[]; R.ziRipple=[];
R.bHF=[]; R.aHF=[]; R.ziHF=[]; R.decimation=1;
R.shortN=1; R.longN=1; R.bShort=[]; R.bLong=[]; R.ziShort=[]; R.ziLong=[];
R.ziHFShort=[]; R.ziHFLong=[];
R.samples=0; R.rippleSamples=0; R.writtenRaw=0; R.writtenRipple=0;
R.fidRaw=-1; R.fidRipple=-1; R.fidRatio=-1; R.fidHFRatio=-1; R.fidSelectivity=-1; R.fidTTL=-1;
R.file=''; R.rippleFile=''; R.ratioFile=''; R.hfRatioFile=''; R.selectivityFile=''; R.ttlFile=''; R.format=''; R.calibrated=false;
R.aboveSamples=0; R.evidenceSamples=0; R.gapSamples=0; R.gapToleranceN=0; R.maxDurationN=1;
R.candidateActive=false; R.candidateCycles=0; R.candidatePeakRatio=0;
R.candidateSelectivitySum=0; R.prevRipple=0; R.artifactHold=0; R.artifactHoldN=1; R.rejectedSharpCount=0;
R.lastTrigger=-inf; R.triggerCount=0; R.refractorySuppressedCount=0; R.triggerTimes=[];
R.ttlValue=0; R.plotMaxRaw=1; R.plotMaxRipple=1;
R.trawbuf=[]; R.tripbuf=[]; R.rawbuf=[]; R.ripbuf=[]; R.ttlbuf=[];
R.pendingRaw=single([]); R.pendingRipple=single([]); R.pendingRatio=single([]);
R.pendingHFRatio=single([]); R.pendingSelectivity=single([]); R.pendingTTL=single([]);
end

function y=ternary(tf,a,b)
if tf, y=a; else, y=b; end
end
