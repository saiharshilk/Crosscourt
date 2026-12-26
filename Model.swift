import SceneKit
import AppKit
import simd

// CCM2 keeps one interleaved vertex block and one index range per material.
// Art/human.py writes the format for athletes, bystanders and equipment.
struct Model {
    let count:Int,skinned:Bool
    private(set) var anchor=[V](),parts=[(name:String,element:SCNGeometryElement)]()
    private let block:Data,stride:Int
    init(_ file:String) {
        let raw=try! Data(contentsOf:assets.appendingPathComponent(file+".mesh"),options:.mappedIfSafe)
        func read<T>(_ offset:Int,_ type:T.Type)->T {raw.withUnsafeBytes{$0.loadUnaligned(fromByteOffset:offset,as:type)}}
        precondition(read(0,UInt32.self)==0x324d4343,"Unexpected model format in "+file)
        count=Int(read(4,UInt32.self))
        let groups=Int(read(8,UInt32.self))
        skinned=read(12,UInt32.self)==1
        stride=skinned ? 56:36
        var offset=16,sizes=[(String,Int)]()
        for _ in 0..<groups {
            let name=String(decoding:raw[raw.startIndex+offset..<raw.startIndex+offset+16].prefix{$0 != 0},as:UTF8.self)
            sizes.append((name,Int(read(offset+16,UInt32.self))));offset+=20
        }
        if skinned {
            for i in 0..<17 {let o=offset+i*12;anchor.append(V(read(o,Float.self),read(o+4,Float.self),read(o+8,Float.self)))}
            offset+=17*12
        }
        block=raw.subdata(in:raw.startIndex+offset..<raw.startIndex+offset+count*stride)
        offset+=count*stride
        for (name,size) in sizes {
            let part=raw.subdata(in:raw.startIndex+offset..<raw.startIndex+offset+size*4)
            parts.append((name,SCNGeometryElement(data:part,primitiveType:.triangles,primitiveCount:size/3,bytesPerIndex:4)))
            offset+=size*4
        }
    }
    private func source(_ data:Data,_ semantic:SCNGeometrySource.Semantic,_ offset:Int,_ width:Int,_ step:Int,_ bytes:Int=4)->SCNGeometrySource {
        SCNGeometrySource(data:data,semantic:semantic,vectorCount:count,usesFloatComponents:bytes==4,componentsPerVector:width,bytesPerComponent:bytes,dataOffset:offset,dataStride:step)
    }
    // Baked occlusion and trim colour share one linear vertex colour.
    private var tint:SCNGeometrySource {
        let colors=block.withUnsafeBytes { bytes in
            (0..<count).map {SIMD4<Float>(bytes.loadUnaligned(fromByteOffset:$0*stride+32,as:SIMD4<UInt8>.self))/255}
        }
        return source(colors.withUnsafeBytes{Data($0)},.color,0,4,16)
    }
    func geometry(_ material:(String)->SCNMaterial)->SCNGeometry {
        let g=SCNGeometry(sources:[source(block,.vertex,0,3,stride),source(block,.normal,12,3,stride),source(block,.texcoord,24,2,stride),tint],elements:parts.map{$0.element})
        g.materials=parts.map{material($0.name)}
        return g
    }
    // Skinning reads tightly packed buffers of its own.
    private func packed(_ offset:Int,_ size:Int)->Data {
        var out=Data(capacity:count*size)
        for i in 0..<count {let a=block.startIndex+i*stride+offset;out.append(block[a..<a+size])}
        return out
    }
    var weights:SCNGeometrySource {source(packed(40,16),.boneWeights,0,4,16)}
    var bones:SCNGeometrySource {source(packed(36,4),.boneIndices,0,4,4,1)}
}

// Surfaces for everything built in Blender. Albedo and height detail come from
// the art scripts. Shader modifiers add the parts a texture cannot carry.
enum Finish {
    private static var shared=[String:SCNMaterial]()
    static func texture(_ p:SCNMaterialProperty,_ file:String,_ tile:Bool=false,_ intensity:CGFloat=1) {
        p.contents=NSImage(contentsOf:assets.appendingPathComponent(file))!
        p.intensity=intensity;p.mipFilter = .linear;p.maxAnisotropy=16
        if tile {p.wrapS = .repeat;p.wrapT = .repeat}
    }
    static func make(_ key:String,_ setup:(SCNMaterial)->Void)->SCNMaterial {
        if let m=shared[key] {return m}
        let m=SCNMaterial();m.name=key;m.lightingModel = .physicallyBased
        setup(m);shared[key]=m;return m
    }
    // Unlit signs need HDR brightness to hold up beside sunlit grass.
    static func glow(_ m:SCNMaterial,_ gain:Float) {
        m.lightingModel = .constant
        m.shaderModifiers=[.fragment:"_output.color.rgb*="+String(gain)+";"]
    }
    private static func mask(_ m:SCNMaterial,_ file:String) {
        let p=SCNMaterialProperty();texture(p,file,true);m.setValue(p,forKey:"mask")
    }
    // `who` selects the painted maps. Rowan and Vale share the detail normals.
    static func athlete(_ who:String,_ part:String)->SCNMaterial {
        make(who+part) { m in
            switch part {
            case "Skin":
                texture(m.diffuse,"Skin"+who+".jpg");texture(m.normal,"SkinBump.jpg",false,0.55)
                m.roughness.contents=0.5
                m.shaderModifiers=[.surface:skin]
            case "Kit":
                texture(m.diffuse,"Kit"+who+".jpg");texture(m.normal,"Kit"+who+"Bump.jpg",false,1)
                m.roughness.contents=0.86;m.isDoubleSided=true
                m.shaderModifiers=[.surface:cloth]
            case "Shoe":
                texture(m.diffuse,"Shoe"+who+".jpg");texture(m.normal,"Shoe"+who+"Bump.jpg",false,1)
                m.roughness.contents=0.58
            case "Band":
                texture(m.diffuse,"Terry.jpg",true);texture(m.normal,"TerryBump.jpg",true,0.9)
                m.roughness.contents=0.95;m.isDoubleSided=true
                m.shaderModifiers=[.surface:cloth]
            case "Face":
                texture(m.diffuse,"Face"+who+".jpg");mask(m,"Face"+who+"Mask.jpg")
                m.roughness.contents=0.6;m.isDoubleSided=true
                m.shaderModifiers=[.surface:face]
            case "Hair":
                texture(m.diffuse,"Hair"+who+".jpg");texture(m.normal,"Hair"+who+"Bump.jpg");mask(m,"Hair"+who+"Mask.jpg")
                m.roughness.contents=0.68;m.isDoubleSided=true
                m.shaderModifiers=[.surface:hair]
            default:
                m.diffuse.contents=NSColor.white;mask(m,"Curl.jpg")
                m.roughness.contents=0.7;m.isDoubleSided=true
                m.shaderModifiers=[.surface:curl]
            }
        }
    }
    static var concrete:SCNMaterial {
        make("Concrete") { m in
            texture(m.diffuse,"Concrete.jpg",true);texture(m.normal,"ConcreteBump.jpg",true,0.6)
            m.roughness.contents=0.88
        }
    }
    static var canvas:SCNMaterial {
        make("Canvas") { m in
            texture(m.diffuse,"banner.png");texture(m.normal,"CanvasBump.jpg",true,0.5)
            m.normal.contentsTransform=SCNMatrix4MakeScale(48,4,1);m.roughness.contents=0.86
        }
    }
    // Club glazing. A faint tint keeps the interior visible.
    static var pane:SCNMaterial {
        make("Pane") { m in
            m.diffuse.contents=color(0x9fb8b4,0.20);m.roughness.contents=0.04;m.metalness.contents=0.35
            m.writesToDepthBuffer=false
        }
    }
    static var lamp:SCNMaterial {
        make("Downlight") { m in
            m.diffuse.contents=color(0xffe9c4);glow(m,4.5)
        }
    }
    static var canopy:SCNMaterial {
        make("Canopy") { m in
            m.diffuse.contents=color(0xf1f2ee);m.roughness.contents=0.6;m.isDoubleSided=true
            m.emission.contents=color(0xdfe8ee);m.emission.intensity=0.55
        }
    }
    // LED fascia. The canvas lettering repeats along the level.
    static func ribbon(_ width:Float)->SCNMaterial {
        make("Ribbon"+String(Int(width))) { m in
            glow(m,3.6);texture(m.diffuse,"banner.png",true)
            let repeats=CGFloat(max(0.5,(width/12).rounded()))
            m.diffuse.contentsTransform=SCNMatrix4Mult(SCNMatrix4MakeScale(repeats,0.42,1),SCNMatrix4MakeTranslation(0,0.25,0))
        }
    }
    // Lifted slightly above real felt so the ball reads at broadcast distance.
    static var felt:SCNMaterial {
        make("Felt") { m in
            texture(m.diffuse,"Felt.jpg");texture(m.normal,"FeltBump.jpg",false,0.8)
            m.roughness.contents=0.96
            m.shaderModifiers=[.surface:"""
            #pragma body
            float nap=1.0-saturate(dot(_surface.normal,_surface.view));
            _surface.emission.rgb+=_surface.diffuse.rgb*(0.30+0.55*nap*nap);
            """]
        }
    }
    // Equipment and grounds tint shared surfaces through vertex colour.
    static func gear(_ part:String)->SCNMaterial {
        make("Gear"+part) { m in
            m.diffuse.contents=NSColor.white
            func coat(_ rough:CGFloat,_ metal:CGFloat=0,_ clear:CGFloat=0) {
                m.roughness.contents=rough;m.metalness.contents=metal
                if clear>0 {m.clearCoat.contents=clear;m.clearCoatRoughness.contents=CGFloat(0.12)}
            }
            switch part {
            case "Frame":coat(0.34,0.15,0.9)
            case "Trim":coat(0.55)
            case "Grip":coat(0.82);texture(m.normal,"TerryBump.jpg",true,0.22)
            case "String":coat(0.38)
            case "Metal":coat(0.30,0.92)
            case "Paint":coat(0.42,0.05,0.35)
            case "Canvas":coat(0.90);m.isDoubleSided=true;texture(m.normal,"CanvasBump.jpg",true,0.8)
            case "Cord":
                texture(m.diffuse,"Cord.jpg",true);mask(m,"CordMask.jpg")
                coat(0.88);m.isDoubleSided=true;m.shaderModifiers=[.surface:cord]
            case "Rubber":coat(0.88)
            case "Plastic":coat(0.44)
            case "Glass":coat(0.06,0.25,1)
            case "Wood":coat(0.52,0,0.3)
            case "Seat":coat(0.50);m.isDoubleSided=true
            case "Fabric":coat(0.86);m.isDoubleSided=true;texture(m.normal,"CanvasBump.jpg",true,0.35)
            case "Terry":
                texture(m.diffuse,"Terry.jpg",true);texture(m.normal,"TerryBump.jpg",true,0.8)
                coat(0.95);m.isDoubleSided=true
            case "Leaf":
                coat(0.62);m.isDoubleSided=true
                m.shaderModifiers=[.surface:"""
                #pragma body
                _surface.emission.rgb+=_surface.diffuse.rgb*0.16;
                """]
            case "Screen","Lamp":
                glow(m,part=="Lamp" ? 6:2.6)
            case "Crowd","Crew":
                texture(m.diffuse,part+".jpg");coat(0.84)
                m.shaderModifiers=[.surface:cloth]
            default:coat(0.7)
            }
        }
    }
    // Mip levels average the mesh away, so far cord widens instead of vanishing.
    private static let cord="""
    #pragma arguments
    texture2d<float> mask;
    #pragma transparent
    #pragma body
    constexpr sampler cut(filter::linear,mip_filter::linear,address::repeat,max_anisotropy(8));
    float2 uv=_surface.diffuseTexcoord;
    float spread=max(length(dfdx(uv)),length(dfdy(uv)))*16.0;
    float cover=mask.sample(cut,uv).r;
    _surface.diffuse.a=saturate(mix(cover*1.15,0.30+cover*0.5,saturate(spread*1.6-0.25)));
    """
    // Light bleeds red through thin skin at grazing angles. Pores break up the sheen.
    private static let skin="""
    #pragma body
    float facing=saturate(dot(_surface.normal,_surface.view));
    float rim=1.0-facing;
    float3 tone=_surface.diffuse.rgb;
    float deep=1.0-saturate(dot(tone,float3(0.33))*2.2);
    _surface.emission.rgb+=tone*float3(0.050,0.014,0.006)*(0.3+rim*rim);
    _surface.emission.rgb+=float3(0.05,0.06,0.07)*rim*rim*rim*rim;
    _surface.roughness=mix(0.52,0.40,deep)+0.10*rim;
    """
    // Knitted fibres catch light along the silhouette.
    private static let cloth="""
    #pragma body
    float edge=1.0-saturate(abs(dot(_surface.normal,_surface.view)));
    _surface.emission.rgb+=(_surface.diffuse.rgb*0.10+float3(0.012))*edge*edge*edge;
    """
    // Eyes fill the first quarter of the atlas. Brows and lashes are cut-outs.
    private static let face="""
    #pragma arguments
    texture2d<float> mask;
    #pragma body
    constexpr sampler cut(filter::linear,mip_filter::linear,address::repeat);
    float2 uv=_surface.diffuseTexcoord;
    if (mask.sample(cut,uv).r<0.42) { discard_fragment(); }
    float eye=(1.0-step(0.5,uv.x))*(1.0-step(0.5,uv.y));
    _surface.roughness=mix(0.75,0.07,eye);
    """
    private static let hair="""
    #pragma arguments
    texture2d<float> mask;
    #pragma body
    constexpr sampler cut(filter::linear,mip_filter::linear,address::repeat);
    if (mask.sample(cut,_surface.diffuseTexcoord).r<0.36) { discard_fragment(); }
    float edge=1.0-saturate(abs(dot(_surface.normal,_surface.view)));
    _surface.emission.rgb+=_surface.diffuse.rgb*0.18*edge*edge;
    """
    // Each shell is offset by 64 in u. Outer shells keep only the curl tips.
    private static let curl="""
    #pragma arguments
    texture2d<float> mask;
    #pragma body
    constexpr sampler cut(filter::linear,mip_filter::linear,address::repeat);
    float2 uv=_surface.diffuseTexcoord;
    float layer=floor((uv.x+32.0)/64.0);
    uv.x-=layer*64.0;
    float reach=(layer+1.0)/10.0;
    float tip=mask.sample(cut,uv).r;
    // Vertex colour carries scalp coverage, which feathers the hairline.
    float cover=smoothstep(0.15,0.85,_surface.diffuse.r);
    if (tip*(0.35+0.65*cover)+0.25*cover<0.16+0.66*reach) { discard_fragment(); }
    float3 strand=mix(float3(0.004,0.003,0.003),float3(0.019,0.015,0.013),reach*reach);
    _surface.diffuse.rgb=strand*(0.7+0.6*tip);
    _surface.roughness=0.96;
    _surface.ambientOcclusion=0.25+0.4*reach;
    """
}
