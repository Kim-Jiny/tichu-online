import Foundation
import Vision
import CoreImage

let a = CommandLine.arguments
let handler = VNImageRequestHandler(url: URL(fileURLWithPath: a[1]))
let request = VNGenerateForegroundInstanceMaskRequest()
try handler.perform([request])
guard let r = request.results?.first else { print("no subject"); exit(1) }
let buf = try r.generateMaskedImage(ofInstances: r.allInstances, from: handler, croppedToInstancesExtent: true)
let image = CIImage(cvPixelBuffer: buf)
try CIContext().writePNGRepresentation(of: image, to: URL(fileURLWithPath: a[2]), format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!)
print("instances", r.allInstances.count)
