// The tests of the macOS shell's library came from AllInOneIMECoreTests with its code, unchanged: they import the core
// only. This brings the library to every file here (its public API: what they use of it is public), and the helpers
// they share with the core's tests (AllInOneIMETestSupport, in the core's checkout).
@_exported import AllInOneIMEMac
@_exported import AllInOneIMETestSupport
