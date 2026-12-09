# Closed-loop ripple-triggered optogenetic stimulation

Custom MATLAB code for online hippocampal ripple detection and closed-loop optogenetic stimulation.

## Requirements

- MATLAB
- Signal Processing Toolbox
- Data Acquisition Toolbox
- NI support package and NI-DAQmx driver
- Compatible NI hardware, such as PCIe-6351

## Installation and operation

Download the MATLAB source file and place it in the MATLAB working directory. No compilation or separate installation of the custom code is required.

Launch the GUI:

```matlab
closed_loop_ripple_ni_gui_v4
```

Select the NI device and input/output channels, adjust the detection and stimulation parameters, and start recording.

The ripple frequency band, detection thresholds, minimum detection duration, refractory interval, and stimulation pulse duration are user-configurable.

Stimulation must be explicitly armed. Verify output timing and pulse duration independently before use.

## Demonstration and expected output

The code is designed for online electrophysiological acquisition and closed-loop optogenetic stimulation using National Instruments data acquisition hardware.

To test the code, launch the GUI, connect a compatible NI device, and configure the input and output channels.

The provided `sample_data.h5` file contains representative experimental output, including raw LFP signals, processed ripple-band signals, detection timestamps, and estimated stimulation command signals.

The sample dataset demonstrates the expected output format and is not intended as input to the GUI.

The recording duration is user-defined. Running the complete acquisition and stimulation program requires compatible NI hardware.
