use crate::native::*;
#[link(name = "ImageIO", kind = "framework")]
extern "C" {
    fn CGImageSourceCreateWithData(d: Id, opts: Id) -> Id;
    fn CGImageSourceCopyPropertiesAtIndex(s: Id, i: usize, o: Id) -> Id;
    fn CGImageSourceCreateThumbnailAtIndex(s: Id, i: usize, o: Id) -> Id;
    static kCGImageSourceCreateThumbnailFromImageAlways: Id;
    static kCGImageSourceCreateThumbnailWithTransform: Id;
    static kCGImageSourceThumbnailMaxPixelSize: Id;
    static kCGImagePropertyPixelWidth: Id;
    static kCGImagePropertyPixelHeight: Id;
}
#[link(name = "Vision", kind = "framework")]
extern "C" {}
#[link(name = "CoreFoundation", kind = "framework")]
extern "C" {
    fn CFRelease(p: Id);
}
pub fn thumb(v: &[u8], limit: usize) -> Option<(Id, String)> {
    unsafe {
        let src = CGImageSourceCreateWithData(data(v), NIL);
        if src.is_null() {
            return None;
        }
        let props = CGImageSourceCopyPropertiesAtIndex(src, 0, NIL);
        if props.is_null() {
            CFRelease(src);
            return None;
        }
        let dim = |k: Id| m!(m!(props,"objectForKey:",k=>Id),"unsignedIntegerValue";usize);
        let w = dim(kCGImagePropertyPixelWidth);
        let h = dim(kCGImagePropertyPixelHeight);
        CFRelease(props);
        if w == 0 || h == 0 || w > 16384 || h > 16384 || w * h > 90_000_000 {
            CFRelease(src);
            return None;
        }
        let keys = [
            kCGImageSourceCreateThumbnailFromImageAlways,
            kCGImageSourceCreateThumbnailWithTransform,
            kCGImageSourceThumbnailMaxPixelSize,
        ];
        let yes = m!(cls("NSNumber"),"numberWithBool:",true=>bool);
        let opts = m!(cls("NSDictionary"),"dictionaryWithObjects:forKeys:",array(&[yes,yes,number(limit)])=>Id,array(&keys)=>Id);
        let im = CGImageSourceCreateThumbnailAtIndex(src, 0, opts);
        CFRelease(src);
        if im.is_null() {
            return None;
        }
        let image = m!(m!(cls("NSImage"),"alloc"),"initWithCGImage:size:",im=>Id,crate::motion::Size::default()=>crate::motion::Size);
        CFRelease(im);
        Some((m!(image, "autorelease"), format!("{w} × {h}")))
    }
}
pub fn ocr(v: &[u8]) -> String {
    let Some((image, _)) = thumb(v, 1600) else {
        return String::new();
    };
    let cg = m!(image,"CGImageForProposedRect:context:hints:",NIL=>Id,NIL=>Id,NIL=>Id);
    if cg.is_null() {
        return String::new();
    }
    let request = m!(cls("VNRecognizeTextRequest"), "new");
    v!(request,"setRecognitionLevel:",1isize=>isize);
    v!(request,"setUsesLanguageCorrection:",false=>bool);
    let handler = m!(m!(cls("VNImageRequestHandler"),"alloc"),"initWithCGImage:options:",cg=>Id,dict(&[])=>Id);
    let mut out = String::new();
    if m!(handler,"performRequests:error:",array(&[request])=>Id,NIL=>Id;bool) {
        for observation in each(m!(request, "results")) {
            let candidates = m!(observation,"topCandidates:",1usize=>usize);
            out.push_str(&string(m!(m!(candidates, "firstObject"), "string")));
            out.push(' ');
            if out.len() >= 8192 {
                break;
            }
        }
    }
    release(handler);
    release(request);
    out.chars().take(8192).collect()
}
