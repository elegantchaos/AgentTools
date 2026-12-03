# Dedicated Validation Simulators

Background validation and foreground UI tests could previously install different builds of the same app on the same simulator. Following the [original checks-device proposal](2026-11-26-checks-test-device.md), validation now uses devices such as `Validation iPhone 27.2` and creates them on demand. Foreground runs can use the existing `Test …` devices. When the newest compatible runtime has no usable validation simulator, the test plan uses an older dedicated device or records a skip.

Destination discovery checks cached device names and identifiers against the current simulator list. Renamed devices and changes to the newest compatible runtime trigger discovery again.
