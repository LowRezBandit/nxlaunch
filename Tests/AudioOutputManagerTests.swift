import CoreAudio
@testable import nxLaunchCore
import Testing

@Suite("AudioOutputCatalog")
struct AudioOutputManagerTests {
    @Test("Counts total channels across AudioBufferList")
    func outputChannelCounting() {
        var zero = AudioBufferList(
            mNumberBuffers: 1,
            mBuffers: AudioBuffer(mNumberChannels: 0, mDataByteSize: 0, mData: nil)
        )
        #expect(AudioOutputCatalog.outputChannelCount(from: &zero) == 0)

        var stereo = AudioBufferList(
            mNumberBuffers: 1,
            mBuffers: AudioBuffer(mNumberChannels: 2, mDataByteSize: 0, mData: nil)
        )
        #expect(AudioOutputCatalog.outputChannelCount(from: &stereo) == 2)
    }

    @Test("Cycles through output devices forward and backward with wrap-around")
    func steppedDeviceCycling() {
        let devices = [
            AudioOutputDevice(id: 10, name: "HDMI Audio"),
            AudioOutputDevice(id: 20, name: "MacBook Pro Speakers"),
            AudioOutputDevice(id: 30, name: "USB DAC"),
        ]

        #expect(AudioOutputCatalog.steppedDevice(from: 10, step: 1, in: devices)?.id == 20)
        #expect(AudioOutputCatalog.steppedDevice(from: 10, step: -1, in: devices)?.id == 30)
        #expect(AudioOutputCatalog.steppedDevice(from: 30, step: 1, in: devices)?.id == 10)
        #expect(AudioOutputCatalog.steppedDevice(from: 999, step: 1, in: devices)?.id == 10)
        #expect(AudioOutputCatalog.steppedDevice(from: 10, step: 1, in: []) == nil)
    }

    @Test("Resolves current default device from AudioOutputState")
    func stateCurrentDevice() {
        let speakers = AudioOutputDevice(id: 20, name: "MacBook Pro Speakers")
        let hdmi = AudioOutputDevice(id: 10, name: "HDMI Audio")
        let state = AudioOutputState(devices: [hdmi, speakers], defaultDeviceID: 20)

        #expect(state.currentDevice == speakers)
        #expect(AudioOutputState(devices: [hdmi], defaultDeviceID: 99).currentDevice == nil)
    }

    @Test("Resolves saved audio preference by UID first, then name fallback")
    func resolveSavedAudioPreference() {
        let hdmi = AudioOutputDevice(id: 10, uid: "HDMI-UID-1", name: "HDMI Audio")
        let speakers = AudioOutputDevice(id: 20, uid: "BuiltInSpeakerDevice", name: "MacBook Pro Speakers")
        let devices = [hdmi, speakers]

        let byUID = SavedAudioPreference(uid: "HDMI-UID-1", name: "Old Name")
        #expect(AudioOutputCatalog.resolveDevice(for: byUID, in: devices) == hdmi)

        let byNameFallback = SavedAudioPreference(uid: "Stale-UID", name: "MacBook Pro Speakers")
        #expect(AudioOutputCatalog.resolveDevice(for: byNameFallback, in: devices) == speakers)

        let missing = SavedAudioPreference(uid: "Missing-UID", name: "Missing DAC")
        #expect(AudioOutputCatalog.resolveDevice(for: missing, in: devices) == nil)
    }
}
