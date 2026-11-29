import AVFoundation
let dir = URL(fileURLWithPath:"/tmp/phone-preview-probe", isDirectory:true)
try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
let url = dir.appendingPathComponent("live.m4a")
var writer: AVAudioFile? = try AVAudioFile(forWriting:url,settings:[AVFormatIDKey:kAudioFormatMPEG4AAC,AVSampleRateKey:48000,AVNumberOfChannelsKey:1,AVEncoderBitRateKey:64000])
func append(_ hz:Double) throws {
 let buffer=AVAudioPCMBuffer(pcmFormat:writer!.processingFormat,frameCapacity:96000)!
 buffer.frameLength=96000
 for i in 0..<96000 { buffer.floatChannelData![0][i]=Float(sin(Double(i)*2 * .pi*hz/48000))*0.1 }
 try writer!.write(from:buffer)
}
try append(440)
let copy=dir.appendingPathComponent("paused-copy.m4a")
try? FileManager.default.removeItem(at:copy)
try FileManager.default.copyItem(at:url,to:copy)
do { let f=try AVAudioFile(forReading:copy); print("OPEN SNAPSHOT: \(f.length)") } catch { print("SNAPSHOT FAILED: \(error)") }
try append(880)
writer=nil
let final=try AVAudioFile(forReading:url)
print("FINAL: \(final.length)")
