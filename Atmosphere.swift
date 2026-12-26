import SceneKit
import AppKit

func texture(_ name:String)->NSImage { NSImage(contentsOf:assets.appendingPathComponent(name))! }

private func skyProbe()->CGImage {
    let pixels=try! Data(contentsOf:assets.appendingPathComponent("Harbour.rgba"))
    let bits=CGBitmapInfo.floatComponents.union(.byteOrder32Little).union(CGBitmapInfo(rawValue:CGImageAlphaInfo.premultipliedLast.rawValue))
    return CGImage(width:512,height:256,bitsPerComponent:32,bitsPerPixel:128,bytesPerRow:512*16,
                   space:CGColorSpace(name:CGColorSpace.extendedLinearSRGB)!,bitmapInfo:bits,
                   provider:CGDataProvider(data:pixels as CFData)!,decode:nil,shouldInterpolate:true,intent:.defaultIntent)!
}

final class Atmosphere {
    let sun=Node(), sky=Node(), reflected=Node()
    let turf=map("court.jpg",true)
    let shafts=Node()
    var vapour=[Node]()
    var drops=[Node]()
    var state=SIMD4<Float>(1,0,0,0)
    var fast:Bool?
    // The components are late afternoon sun, cloud, rain and mist.
    private let weather:[SIMD4<Float>]=[.init(1,0,0,0),.init(0,1,0,0),.init(0,0,1,0),.init(0,0,0,1)]
    func install(_ scene:SCNScene,_ camera:Node) {
        let root=scene.rootNode
        let lens=camera.camera!
        lens.wantsHDR=true;lens.wantsExposureAdaptation=false
        lens.exposureOffset=0.32;lens.bloomIntensity=0.14;lens.bloomThreshold=2.3
        lens.bloomBlurRadius=5;lens.vignettingIntensity=0.22;lens.vignettingPower=0.5
        lens.saturation=1.04;lens.contrast=0.05
        lens.screenSpaceAmbientOcclusionRadius=0.55;lens.screenSpaceAmbientOcclusionBias=0.025
        lens.screenSpaceAmbientOcclusionDepthThreshold=0.25;lens.screenSpaceAmbientOcclusionNormalThreshold=0.25
        scene.lightingEnvironment.contents=skyProbe()
        scene.lightingEnvironment.intensity=0.69
        for light in [sun,sky,reflected] {
            light.light=SCNLight();light.light!.type = .directional;root.addChildNode(light)
        }
        sun.simdPosition=V(-12.5,15.5,-8.5);sun.look(at:SCNVector3Zero)
        sky.simdPosition=V(5,7,6);sky.look(at:SCNVector3Zero)
        reflected.simdPosition=V(0,-5,1);reflected.look(at:SCNVector3Zero)
        reflected.light!.color=color(0xc9dc95);reflected.light!.intensity=94
        let l=sun.light!
        l.castsShadow=true;l.shadowMode = .deferred
        l.orthographicScale=20;l.shadowRadius=4;l.shadowBias=0.002
        l.maximumShadowDistance=80
        turf.lightingModel = .physicallyBased
        turf.normal.contents=texture("Blade.png");turf.normal.intensity=0.47
        turf.roughness.contents=texture("Dew.jpg")
        turf.ambientOcclusion.contents=texture("Bounce.png")
        for p in [turf.normal,turf.roughness,turf.ambientOcclusion] {p.mipFilter = .linear;p.maxAnisotropy=12}
        let blades=SCNMaterialProperty()
        Finish.texture(blades,"Blades.jpg",true)
        turf.setValue(blades,forKey:"blades")
        turf.shaderModifiers=[.surface:Self.lawn]
        root.plane(.zero,24.32,40.96,turf,true)
        root.addChildNode(shafts)
        // Sample light scattering inside the sunlit air. Each plane samples
        // the same world-space light field through a different depth.
        let medium=SCNMaterial()
        medium.lightingModel = .constant
        medium.diffuse.contents=NSColor.white
        medium.isDoubleSided=true
        medium.writesToDepthBuffer=false
        medium.blendMode = .add
        medium.shaderModifiers=[.fragment:Self.volume]
        let steps=22
        var points=[SCNVector3](),tex=[CGPoint](),indices=[Int32]()
        for j in 0..<steps {
            let z = -18.9+Float(j)*0.64
            let a=Int32(points.count)
            for y:Float in [0,7] {
                for x:Float in [-11.7,10.4] {
                    points.append(SCNVector3(x,y,z))
                    tex.append(CGPoint(x:CGFloat((x+z*0.45+22)/44),y:CGFloat(y/7)))
                }
            }
            indices += [a,a+1,a+2,a+1,a+3,a+2]
        }
        let volume=SCNGeometry(sources:[SCNGeometrySource(vertices:points),SCNGeometrySource(textureCoordinates:tex)],elements:[SCNGeometryElement(indices:indices,primitiveType:.triangles)])
        volume.firstMaterial=medium;shafts.geometry=volume;shafts.castsShadow=false;shafts.renderingOrder=20
        for i in 0..<18 {
            let m=map("Wisp.png")
            m.writesToDepthBuffer=false;m.blendMode = .alpha
            let node=root.plane(.zero,Float(3+i%4),Float(2+i%3),m)
            node.renderingOrder=30+i
            vapour.append(node)
        }
        for i in 0..<3 {
            let n=root.add(Self.rain(i))
            n.castsShadow=false;n.renderingOrder=58+i
            drops.append(n)
        }
    }
    func animate(_ game:Match,scene:SCNScene,lens:SCNCamera,dt:Float) {
        let time=game.clock
        let u=time/30
        let index=Int(u)%4
        let f=ease((u-floor(u)-0.61)/0.39)
        let goal=game.weather==0 ? weather[index]*(1-f)+weather[(index+1)%4]*f:weather[game.weather-1]
        if dt>0.3 {state=goal}
        else {state+=(goal-state)*(1-exp(-dt*1.9))}
        let clear=state.x,rain=state.z,mist=state.w
        if fast != game.fast {
            fast=game.fast
            let pixels=game.fast ? 2048:3072
            sun.light!.shadowMapSize=CGSize(width:pixels,height:pixels)
            sun.light!.shadowSampleCount=game.fast ? 4:12
            lens.bloomIntensity=game.fast ? 0:0.14
            lens.screenSpaceAmbientOcclusionIntensity=game.fast ? 0:0.85
        }
        sun.light!.color=NSColor(srgbRed:1,green:CGFloat(0.985-0.045*clear),blue:CGFloat(0.97-0.185*clear),alpha:1)
        shafts.isHidden=game.fast || clear+mist < 0.02
        shafts.geometry!.firstMaterial!.setValue(SCNVector3(clear,mist,time),forKey:"aerosol")
        sun.light!.intensity=CGFloat(365+clear*1390+mist*240-rain*160)
        sun.light!.shadowColor=color(0x121a22,CGFloat(0.15+clear*0.35+mist*0.17))
        sky.light!.color=color(0xc2d8fa);sky.light!.intensity=CGFloat(430+state.y*144)
        scene.lightingEnvironment.intensity=CGFloat(0.82+0.16*state.y-0.14*rain)
        scene.fogColor=NSColor(srgbRed:CGFloat(0.69+clear*0.27-rain*0.28),green:CGFloat(0.75+clear*0.08-rain*0.26),blue:CGFloat(0.8-clear*0.13-rain*0.22),alpha:1)
        scene.fogStartDistance=CGFloat(16-10*mist);scene.fogEndDistance=CGFloat(179+clear*39-rain*64-mist*83)
        scene.fogDensityExponent=2.25
        // Clear days keep the painted sky. Cloud, rain and mist fade it to grey.
        scene.background.intensity=CGFloat(2.7*clear+0.95*state.y+0.55*rain+1.2*mist)
        turf.setValue(SCNVector4(clear,rain,mist,time),forKey:"conditions")
        for (i,n) in vapour.enumerated() {
            let phase=(time*0.058+Float(i)*0.382).truncatingRemainder(dividingBy:1)
            let side:Float=i%2==0 ? -1:1
            let x=side*(9.7+sin(time*0.16+Float(i)))+phase*1.7
            n.simdPosition=V(x,0.2+phase*1.75,-17+Float(i%5)*2.7)
            n.eulerAngles.z=CGFloat(sin(time*0.13+Float(i))*0.41)
            n.opacity=CGFloat(sin(phase*Float.pi)*(mist*0.184+rain*0.044+clear*0.016))
            n.isHidden=game.fast && i%3 != 0
        }
        for (i,n) in drops.enumerated() {
            n.isHidden=rain<0.01 || (game.fast && i==2)
            n.opacity=CGFloat(rain*0.19)
            let p=(time*(0.67+Float(i)*0.063)).truncatingRemainder(dividingBy:1)
            n.simdPosition=V(p*1.6,-p*10,0)
        }
    }
    // Two stacked sections make a seamless, deterministic falling curtain.
    private static func rain(_ seed:Int)->SCNGeometry {
        var v=[SCNVector3](),idx=[Int32]()
        var r=UInt32(seed+4)
        func rand()->Float {r=r &* 1664525 &+ 1013904223;return Float(r>>8)/16777216}
        for _ in 0..<1950 {
            let x=rand()*27-14.3,y=rand()*10,z=rand()*40-19.4
            let dy=0.064+rand()*0.09
            for j:Float in [0,1] {
                let start=Int32(v.count),a=x-1.6*j,b=y+10*j
                v += [SCNVector3(a,b,z),SCNVector3(a+0.012,b,z),SCNVector3(a-0.16*dy,b+dy,z)]
                idx += [start,start+1,start+2]
            }
        }
        let g=SCNGeometry(sources:[SCNGeometrySource(vertices:v)],elements:[SCNGeometryElement(indices:idx,primitiveType:.triangles)])
        let m=SCNMaterial();m.lightingModel = .constant;m.diffuse.contents=color(0xe4f2fc);m.isDoubleSided=true
        m.writesToDepthBuffer=false;m.blendMode = .add;g.firstMaterial=m
        return g
    }
    private static let volume="""
    #pragma arguments
    float3 aerosol;
    #pragma transparent
    #pragma body
    float2 uv = _surface.diffuseTexcoord;
    float x = uv.x*44.0-22.0;
    float h = uv.y*7.0;
    float u = x + h*1.9;
    float b = 0.64*exp(-pow(abs((u+9.0)*0.42),2.0)) + 0.18*exp(-abs((u+5.2)*3.3)) + 0.14*exp(-abs((u+4.4)*1.8));
    float shift = sin(0.4*x + h + aerosol.z*0.51);
    float air = b*(0.78+0.14*shift) * (0.29+0.71*smoothstep(0.0,3.4,h)) * smoothstep(-19.0,-14.0,x);
    float gain = (aerosol.x*0.017+aerosol.y*0.014)*air;
    _output.color = float4(mix(float3(1.0,0.71,0.38),float3(0.91,0.95,1.0),aerosol.y)*gain,1.0);
    """
    private static let lawn="""
    #pragma arguments
    float4 conditions;
    texture2d<float> blades;
    #pragma body
    constexpr sampler tile(filter::linear,mip_filter::linear,address::repeat,max_anisotropy(8));
    float2 p = (_surface.diffuseTexcoord - 0.5) * float2(24.32,40.96);
    float gust=conditions.w*0.13;
    float cloud=0.5+0.25*sin(dot(p,float2(0.34,0.21))+gust)+0.25*sin(dot(p,float2(-0.14,0.41))+gust*0.66);

    float wet=conditions.y;
    float pool=smoothstep(0.57,0.93,cloud+0.10*sin(p.x*2.4+p.y*1.74));
    _surface.diffuse.rgb *= (0.79+0.21*smoothstep(0.17,0.7,cloud))*(1.0-0.34*wet);
    // Vary the nap across mower passes. Preserve chalk and worn soil.
    float3 lawnColor=_surface.diffuse.rgb;
    float greenMask=smoothstep(0.01,0.085,lawnColor.g-lawnColor.r*0.82);
    float turfMask=greenMask*(1.0-smoothstep(0.24,0.54,lawnColor.b));
    float nap=tanh(12.0*sin(p.x*2.29));
    float fleck=sin(p.x*13.8+p.y*8.1)*sin(p.y*16.1-p.x*6.9);
    float3 grass=lawnColor*float3(1.00,0.76,1.04)*(1.0+0.050*nap+0.030*fleck);
    _surface.diffuse.rgb=mix(lawnColor,grass,turfMask);
    // Two scales of drawn blades hide the repeat. The nap flips between passes.
    float3 near=blades.sample(tile,float2(p.x,p.y*nap)*2.0).rgb;
    float3 wide=blades.sample(tile,float2(p.x*0.83+p.y*0.56,p.y*0.83-p.x*0.56)*0.61).rgb;
    // Dividing by the smallest mip keeps the court colour whichever way the
    // renderer decodes the detail image.
    float3 middle=blades.sample(tile,float2(0.5),level(10.0)).rgb;
    float3 sward=near*wide/(middle*middle)*1.12;
    _surface.diffuse.rgb*=mix(float3(1.0),clamp(sward,float3(0.25),float3(2.2)),0.62*(0.35+0.65*greenMask));
    float rough = 0.5 - pool*0.28 + (_surface.roughness-0.7)*0.19;
    if (wet>0.01) {
        float2 tile = p*3.0;
        float2 seed = fract(floor(tile)*float2(0.1031,0.0973));
        seed += dot(seed, seed.yx+33.33);
        float rand = fract((seed.x+seed.y)*seed.x);
        float age = fract(rand+conditions.w*(1.2+rand));
        float radius = length(fract(tile)-0.5+0.29*(seed-floor(seed)-0.5));
        float ring = (1.0-smoothstep(0.0,0.046,abs(radius-age*0.32)))*(1.0-age);
        _surface.diffuse.rgb += 0.085*wet*pool*ring;
        rough += 0.15*ring;
    }
    _surface.roughness = mix(0.79+_surface.roughness*0.17,rough,wet);
    """
}
