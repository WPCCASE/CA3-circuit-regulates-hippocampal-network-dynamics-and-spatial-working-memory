# Closed-loop ripple-triggered optogenetic stimulation

Custom MATLAB research code for online detection of hippocampal ripples and closed-loop optogenetic stimulation, associated with the manuscript *CA3 circuit regulates hippocampal network dynamics and spatial working memory*.

## 1. Overview

The program provides a graphical user interface (GUI) for continuous local field potential (LFP) acquisition, online ripple detection, stimulation triggering, signal visualization, and data storage using National Instruments (NI) data acquisition hardware. All custom functions are included in a single MATLAB source file, `closed_loop_ripple_ni_gui_v4.m`. No additional custom MATLAB files or compilation are required.

The V4 distribution contains two detector presets (V2 and V3). It uses an adaptive root-mean-square (RMS) detector with additional duration, oscillation-cycle, and broadband artifact rejection criteria.

## 2. System requirements

- MATLAB R2020a or later (as specified in the source code; compatibility across releases has not been established).
- MATLAB Data Acquisition Toolbox.
- MATLAB Signal Processing Toolbox.
- Data Acquisition Toolbox Support Package for National Instruments NI-DAQmx Devices and a compatible NI-DAQmx driver.
- A Windows computer with compatible NI data acquisition hardware supporting voltage analog input (AI) and analog output (AO), such as the NI PCIe-6351.
- An external electrophysiological amplifier and, for closed-loop stimulation, a compatible stimulation controller.

## 3. Installation

1. Download or clone this repository.
2. Install MATLAB, the required toolboxes, the NI support package, and the appropriate NI-DAQmx driver if they are not already installed.
3. Connect the NI data acquisition device and verify that MATLAB recognizes it.
4. Place `closed_loop_ripple_ni_gui_v4.m` in the MATLAB current folder or add its directory to the MATLAB path. The filename must match the MATLAB function name.

No separate installation or compilation of the custom code is required. Setup time depends on whether MATLAB, the required dependencies, and the NI hardware are already configured.

## 4. Instructions for use

To launch the GUI using the default V2 detector preset, enter the following in the MATLAB Command Window:

```matlab
closed_loop_ripple_ni_gui_v4
```

To launch the GUI using the alternative V3 detector preset:

```matlab
closed_loop_ripple_ni_gui_v4('v3')
```

1. Click **Refresh** and select the appropriate NI device.
2. Specify the analog input and output channels (default: `ai0` and `ao0`, respectively).
3. Set the acquisition rate, ripple frequency band, detection threshold, minimum detection duration, refractory interval, and stimulation pulse duration as appropriate.
4. Select the output directory, recording name, and file format (HDF5 or binary DAT).
5. Leave **ARM stimulation** unchecked for acquisition and detector testing without stimulation. The program will record detected trigger timestamps without issuing high-voltage commands on the analog output.
6. Click **START RECORDING**. The adaptive detector initializes its baseline before detecting ripples.
7. Monitor the raw LFP, ripple-band signal, detector status, and estimated analog output command state in the GUI.
8. Click **STOP / AO LOW** to stop recording, request a low analog output, and save buffered data.

For stimulation experiments, the analog output and stimulation controller must be configured and independently verified before explicitly arming stimulation. The program commands 0 V and 5 V on the analog output; these are control signals, not direct stimulation of tissue. Verify output amplitude, pulse width, and timing using an independent recording or oscilloscope before connecting the stimulation system.

## 5. Ripple detection algorithm

The incoming LFP is low-pass filtered and downsampled to 1,250 Hz. The downsampled signal is band-pass filtered to isolate ripple activity. The detector computes the ratio of short-window RMS (8 ms) to continuously updated long-window RMS (2 s). Candidate events are evaluated using amplitude thresholds, duration, oscillation-cycle count, and ripple-band selectivity relative to high-frequency activity. A refractory interval is applied before issuing a new stimulation command.

The following values are the software defaults, not necessarily the settings used in every experiment. Some parameters can be adjusted in the GUI.

| Parameter | V2 (default) | V3 |
| --- | --- | --- |
| Raw acquisition rate | 20,000 Hz | 20,000 Hz |
| Ripple processing rate | 1,250 Hz | 1,250 Hz |
| Ripple band | 100–250 Hz | 100–250 Hz |
| Short RMS window | 8 ms | 8 ms |
| Long RMS window | 2 s | 2 s |
| Onset RMS ratio | 1.6 | 1.45 |
| Confirmation RMS ratio | 2.0 | 1.8 |
| End RMS ratio | 1.2 | 1.15 |
| Minimum detection evidence duration | 20 ms | 15 ms |
| Maximum candidate duration setting | 200 ms | 200 ms |
| Gap tolerance | 10 ms | 12 ms |
| Minimum oscillation cycles | 3 | 2 |
| Artifact frequency band | 300–500 Hz | 300–500 Hz |
| Artifact RMS ratio threshold | 3.0 | 4.0 |
| Minimum ripple selectivity | 1.4 | 1.2 |
| Artifact hold duration | 5 ms | 3 ms |
| Nominal output pulse duration | 100 ms | 100 ms |
| Refractory interval | 200 ms | 150 ms |

## 6. Demonstration and expected output

The current release supports a hardware-based demonstration. With compatible NI hardware connected, launch the GUI, leave stimulation disarmed, and provide an LFP input or an externally generated test signal containing ripple-band activity. Start acquisition and inspect the displayed raw signal, filtered ripple activity, and detected trigger count. Stop the recording and inspect the saved output files.

Expected output consists of the recorded input signal, filtered ripple-band signal, RMS ratio, artifact ratio, ripple selectivity, detected trigger timestamps, and estimated analog output command state. The exact number and timing of detections depend on the input signal and selected settings.

The online acquisition runtime is determined by the user.

### Hardware-independent replay

Place `demo_offline_ripple_detection.m` and a compatible HDF5 recording (e.g., `probe42_light2.h5`) in the MATLAB current folder. The demonstration requires the Signal Processing Toolbox but does not require NI hardware or the Data Acquisition Toolbox.

```matlab
[T,S,summary] = demo_offline_ripple_detection('probe42_light2.h5');
```

By default, the replay reads the actual detector settings from the recording's `parameters_json` attribute; these are recording-specific and are not universal detection thresholds. To explore other settings, pass a structure of overrides:

```matlab
settings = struct('refractorySec',0.5,'minDetectMs',15, ...
    'rippleBand',[100 250],'thresholdRatio',1.5,'confirmRatio',2.0);
[T,S,summary] = demo_offline_ripple_detection('probe42_light2.h5',settings);
```

Adjustable fields: `rippleFs`, `rippleBand`, `shortRmsMs`, `longRmsSec`, `thresholdRatio`, `confirmRatio`, `endRatio`, `minDetectMs`, `maxDurationMs`, `gapToleranceMs`, `minCycles`, `artifactBand`, `artifactRatioThreshold`, `minSelectivity`, `artifactHoldMs`, and `refractorySec`. The raw acquisition rate is read from the recording metadata and must not be changed to tune the detector. The replay does not command hardware or simulate physical pulse duration.

The demonstration displays recorded and replayed trigger times and saves `replay_triggers.csv` and `replay_parameters.json` (effective detector settings, comparison summary and processing/matching runtime). Existing output files with these names are overwritten on each run; rename them or use a separate working folder to retain multiple runs. The recorded triggers are a reproduction reference, not independently annotated biological ground truth. Overrides are intended for exploration, not exact reproduction of the original recording. MATLAB execution and runtime of the replay still require local verification.

## 7. Output data

For HDF5 recordings, the following datasets are saved:

| Dataset | Description | Sampling rate |
| --- | --- | --- |
| `/raw_lfp_V` | Raw acquired voltage | Native acquisition rate (default 20 kHz) |
| `/ripple_band_V` | Filtered ripple-band voltage | 1,250 Hz |
| `/ripple_rms_ratio` | Short-to-long RMS ratio | 1,250 Hz |
| `/artifact_hf_ratio` | High-frequency artifact RMS ratio | 1,250 Hz |
| `/ripple_selectivity` | Ripple selectivity metric | 1,250 Hz |
| `/ttl_command_V` | Estimated analog output command state | Native acquisition rate |
| `/events/triggers_sec` | Detector trigger timestamps (seconds) | Event-based |

Recording parameters are stored as HDF5 attributes or, for binary recordings, in a JSON metadata sidecar. Binary data are stored as separate little-endian float32 streams.

## 8. Timing and hardware limitations

MATLAB callback and timer execution is not hard real-time. Although the default requested callback interval is 5 ms, the software enforces a minimum callback size of 1,000 scans, corresponding to 50 ms at 20 kHz. Actual processing and output latency may vary with hardware and system load.

The saved trigger timestamps represent signal-domain detection times, not independently measured physical analog output onset times. The saved output command trace is a callback-level estimate, not a hardware-recorded TTL waveform. Actual stimulation onset, pulse duration, and latency should be independently measured. The program requests a low output during setup, stopping, and error handling, but cannot guarantee a low output following hardware or driver failure.

## 9. Code availability

Source code repository:

https://github.com/WPCCASE/CA3-circuit-regulates-hippocampal-network-dynamics-and-spatial-working-memory

This repository provides custom research code. For questions about the code or its use in the associated study, contact the corresponding author.
