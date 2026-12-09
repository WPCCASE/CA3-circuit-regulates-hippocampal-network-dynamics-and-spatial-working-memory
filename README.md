# Closed-loop ripple-triggered optogenetic stimulation

## Description

Custom MATLAB code for online detection of hippocampal ripples and closed-loop optogenetic stimulation.

## System requirements

- MATLAB
- Data Acquisition Toolbox
- Signal Processing Toolbox
- National Instruments DAQ support package
- NI-DAQmx driver
- Compatible National Instruments data acquisition device (NI PCIe-6351)

## Installation

Download the MATLAB source file and place it in the MATLAB working directory. No compilation or separate installation of the custom code is required.

## Instructions for use

Run `closed_loop_ripple_ni_gui_v4` in MATLAB to launch the graphical user interface. Select the NI device, configure the input and output channels, and specify the ripple detection and stimulation parameters.

Stimulation is disabled by default and must be explicitly armed. Verify the output waveform independently before connecting the stimulation system.

## Expected output

The code records raw LFP signals, ripple-band signals, detection timestamps, and estimated stimulation command signals. Data are saved in HDF5 or binary format.

## Runtime

The code operates continuously during electrophysiological recording. Recording duration is determined by the user.
