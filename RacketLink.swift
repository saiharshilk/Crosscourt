import Cocoa
import Network
import Security
import CoreImage

struct Packet:Codable {
    let id:String, seq:Int, time:Double, rate:[Float], gravity:[Float], acceleration:[Float], tap:Int
    var angles:[Float]?=nil
    var valid:Bool {
        (angles.map{$0.count==3 && $0.allSatisfy{$0.isFinite && abs($0)<=360}} ?? true) &&
        UUID(uuidString:id) != nil && seq>=0 && time.isFinite && tap>=0 &&
        [rate,gravity,acceleration].allSatisfy{$0.count==3 && $0.allSatisfy{$0.isFinite && abs($0)<10000}}
    }
}
final class RacketLink {
    let token=UUID().uuidString, queue=DispatchQueue(label:"club.harbour.racket")
    var listener:NWListener?, clients=[ObjectIdentifier:NWConnection]()
    var phone="", sequence = -1
    // Seconds without a complete request before a connection is dropped.
    var patience=30.0
    private var heard=[ObjectIdentifier:DispatchTime]()
    var receive:((Packet)->Void)?, ready:((String,URL)->Void)?, failed:((String)->Void)?
    private let page=try! Data(contentsOf:assets.appendingPathComponent("racket.html"))
    static func address()->String? {
        var head:UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head)==0 else {return nil}
        defer {freeifaddrs(head)}
        var choices=[String:String]()
        var next=head
        while let node=next {
            let entry=node.pointee;next=entry.ifa_next
            let name=String(cString:entry.ifa_name)
            guard name.hasPrefix("en"),let a=entry.ifa_addr,a.pointee.sa_family==AF_INET else {continue}
            var host=[CChar](repeating:0,count:128)
            if getnameinfo(a,socklen_t(a.pointee.sa_len),&host,socklen_t(host.count),nil,0,NI_NUMERICHOST)==0 {
                let ip=String(cString:host)
                let octets=ip.split(separator:".").compactMap{Int($0)}
                if ip.hasPrefix("10.") || ip.hasPrefix("192.168.") || (octets.count==4 && octets[0]==172 && (16...31).contains(octets[1])) {choices[name]=ip}
            }
        }
        return choices.keys.sorted().first.flatMap{choices[$0]}
    }
    private func credentials(_ ip:String,_ folder:URL)throws->(SecIdentity,URL) {
        let fm=FileManager.default
        try fm.createDirectory(at:folder,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        try fm.createDirectory(at:folder.appendingPathComponent("Public"),withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        let cert=folder.appendingPathComponent("Public/Crosscourt.cer"),p12=folder.appendingPathComponent("server.p12")
        let password=folder.appendingPathComponent("password")
        if !fm.fileExists(atPath:p12.path) || !fm.fileExists(atPath:cert.path) || !fm.fileExists(atPath:password.path) || Date().timeIntervalSince((try? p12.resourceValues(forKeys:[.contentModificationDateKey]).contentModificationDate) ?? .distantPast)>88*86400 {
            let secret=UUID().uuidString, task=Process()
            task.executableURL=URL(fileURLWithPath:"/bin/bash")
            task.arguments=[assets.appendingPathComponent("pair.sh").path,folder.path,ip,String(token.prefix(6))]
            task.environment=["PASS":secret,"PATH":"/bin:/usr/bin"]
            task.standardError=FileHandle.nullDevice
            try task.run();task.waitUntilExit()
            guard task.terminationStatus==0 else {throw CocoaError(.fileWriteUnknown)}
            try secret.write(to:password,atomically:true,encoding:.utf8)
        }
        guard #available(macOS 15,*) else {throw CocoaError(.featureUnsupported)}
        var result:CFArray?
        let options=[kSecImportExportPassphrase as String:try String(contentsOf:password,encoding:.utf8),kSecImportToMemoryOnly as String:true] as [String:Any]
        let status=SecPKCS12Import(try Data(contentsOf:p12) as CFData,options as CFDictionary,&result)
        guard status==errSecSuccess,let items=result as? [[String:Any]],let identity=items.first?[kSecImportItemIdentity as String] else {throw CocoaError(.fileReadCorruptFile)}
        return (identity as! SecIdentity,cert)
    }
    func start(test:URL?=nil) {
        queue.async { [self] in
            guard let ip=test==nil ? Self.address():"127.0.0.1" else {failed?("Connect the Mac to private Wi-Fi, then retry.");return}
            do {
                let folder=test ?? FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("Crosscourt/Pairing/"+ip)
                let (identity,cert)=try credentials(ip,folder)
                let tls=NWProtocolTLS.Options()
                sec_protocol_options_set_local_identity(tls.securityProtocolOptions,sec_identity_create(identity)!)
                let params=NWParameters(tls:tls,tcp:NWProtocolTCP.Options())
                params.requiredLocalEndpoint = .hostPort(host:NWEndpoint.Host(ip),port:.any)
                let l=try NWListener(using:params)
                listener=l
                l.stateUpdateHandler={ [weak self,weak l] state in
                    if case .ready=state,let port=l?.port {
                        guard let self=self else {return}
                        self.ready?("https://"+ip+":"+String(port.rawValue)+"/#"+self.token,cert)
                    }
                    if case .failed=state {self?.failed?("Local connection unavailable. Check Wi-Fi permissions.")}
                }
                l.newConnectionHandler={ [weak self] c in self?.accept(c) }
                l.start(queue:queue)
            } catch {failed?("Could not start local HTTPS. Check the setup guide.")}
        }
    }
    func stop() {
        queue.async { [self] in listener?.cancel();listener=nil;for c in clients.values {c.cancel()};clients.removeAll()}
    }
    private func accept(_ c:NWConnection) {
        guard clients.count<12 else {c.cancel();return}
        let key=ObjectIdentifier(c);clients[key]=c
        c.stateUpdateHandler={ [weak self] state in
            switch state {case .failed,.cancelled:self?.clients[key]=nil;self?.heard[key]=nil;default:break}
        }
        heard[key] = .now()
        c.start(queue:queue);read(c,Data());expire(c)
    }
    // Close idle connections only. Safari streams a whole match over one, and
    // cutting it would drop packets for a new handshake in the middle of a rally.
    private func expire(_ c:NWConnection) {
        guard let last=heard[ObjectIdentifier(c)] else {return}
        queue.asyncAfter(deadline:last+patience){[weak self,weak c] in
            guard let self=self,let c=c,let latest=self.heard[ObjectIdentifier(c)] else {return}
            if latest+self.patience <= .now() {c.cancel()} else {self.expire(c)}
        }
    }
    private func read(_ c:NWConnection,_ prior:Data) {
        c.receive(minimumIncompleteLength:1,maximumLength:8192){[weak self] data,_,done,error in
            guard let self=self,let data=data,error==nil,prior.count+data.count<16384 else {c.cancel();return}
            let all=prior+data
            guard let end=all.range(of:Data("\r\n\r\n".utf8)) else {if done {c.cancel()} else {self.read(c,all)};return}
            let lines=String(decoding:all[..<end.lowerBound],as:UTF8.self).components(separatedBy:"\r\n")
            let length=Int(lines.first{$0.lowercased().hasPrefix("content-length:")}?.dropFirst(15).trimmingCharacters(in:.whitespaces) ?? "0") ?? -1
            guard (0...2048).contains(length) else {c.cancel();return}
            let body=all[end.upperBound...]
            if body.count<length && !done {self.read(c,all);return}
            guard body.count==length else {c.cancel();return}
            self.heard[ObjectIdentifier(c)] = .now()
            var status="403 Forbidden",payload=Data(),mime="text/plain"
            if lines.first=="GET / HTTP/1.1" {
                status="200 OK";payload=self.page;mime="text/html; charset=utf-8"
            } else if lines.first=="POST /motion HTTP/1.1",lines.contains(where:{$0.lowercased()=="x-racket: "+self.token.lowercased()}),
                      let p=try? JSONDecoder().decode(Packet.self,from:body),p.valid,(self.phone.isEmpty || self.phone==p.id) {
                status="204 No Content";self.phone=p.id
                if p.seq>self.sequence {self.sequence=p.seq;self.receive?(p)}
            }
            // Without a length Safari waits on refused requests, such as its icon
            // lookups, and each one holds a connection open.
            let size=status.hasPrefix("204") ? "":"Content-Length: "+String(payload.count)+"\r\n"
            let header="HTTP/1.1 "+status+"\r\nCache-Control: no-store\r\nReferrer-Policy: no-referrer\r\nContent-Security-Policy: default-src 'none'; connect-src 'self'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; frame-ancestors 'none'\r\nContent-Type: "+mime+"\r\n"+size+"\r\n"
            c.send(content:Data(header.utf8)+payload,completion:.contentProcessed{[weak self] e in
                if e != nil || done {c.cancel()} else {self?.read(c,Data())}
            })
        }
    }
}
