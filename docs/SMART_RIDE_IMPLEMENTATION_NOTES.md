# SmartRide implementation notes

This change adds an initial, optional SmartRide projection path.

## Included
- `ProjectionMode.smartRide` contract case.
- `ConnectionModel.startSmartRide()` and connection routing through the existing PXC link.
- `SmartRideController`, which renders a landscape dark display list using the existing `DashRenderer` pipeline.
- Thread-safe projection routing between the existing Dash UI and SmartRide display lists.
- Home-screen SmartRide entry point.
- Handlebar key navigation between SmartRide sections; ENTER on the Music section sends the existing Apple Music play/pause command.
- SmartRide is included in own-UI projection, hold-screen, and locked-session diagnostics.

## Deliberate limitations of this first implementation
- This is an initial SmartRide shell, not a complete CarPlay replacement or certified CarPlay implementation.
- Navigation, phone calling, and live motorcycle telemetry tiles are not yet wired into the SmartRide cards.
- The SmartRide screen currently uses text/card elements and the existing Apple Music now-playing metadata; artwork and richer page-specific actions remain follow-up work.
- TFT touch input is not required; physical handlebar keys are the primary input path.

## Verification
The Swift Package target `OpenCfMotoAppModel` builds successfully with Swift on the available host. A full iOS app build and on-bike PXC/TFT validation still require an Apple toolchain and hardware.
