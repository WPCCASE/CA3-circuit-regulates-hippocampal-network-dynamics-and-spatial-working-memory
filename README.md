# Closed-loop ripple-triggered optogenetic stimulation

Custom MATLAB code for online hippocampal ripple detection and closed-loop optogenetic stimulation.

## Requirements

- MATLAB
- Signal Processing Toolbox
- Data Acquisition Toolbox (online recording only)
- NI support package and NI-DAQmx driver (online recording only)
- Compatible NI hardware, such as PCIe-6351 (online recording only)

## Installation and online recording

Download the files and place them in the MATLAB working directory. No compilation or separate installation is required.

Launch the GUI:

```matlab
closed_loop_ripple_ni_gui_v4
```

Select the NI device and input/output channels, adjust the detection and stimulation parameters, and start recording.

The ripple frequency band, detection thresholds, minimum detection duration, refractory interval, and stimulation pulse duration are user-configurable.

Stimulation must be explicitly armed. Verify output timing and pulse duration independently before use.

## Offline demonstration

The offline demonstration does not require NI hardware. Place `sample_data.h5` and `demo_offline_ripple_detection.m` in the same folder and run:

```matlab
[T,S,summary] = demo_offline_ripple_detection('sample_data.h5');
```

The script uses the parameters stored in the sample recording by default. Users can also customize detection parameters:

```matlab
settings = struct('refractorySec',0.5,'minDetectMs',15);
[T,S,summary] = demo_offline_ripple_detection('sample_data.h5',settings);
```

## Expected output

The demonstration compares detected ripple timestamps with the recorded triggers and generates:

- replay_triggers.csv
- replay_parameters.json

Runtime depends on the recording length and computer performance.

Online recordings are saved in HDF5 or binary format. Detection timestamps represent algorithm detection times rather than measured stimulation onset times. The saved stimulation command trace is not a hardware-recorded TTL signal.
