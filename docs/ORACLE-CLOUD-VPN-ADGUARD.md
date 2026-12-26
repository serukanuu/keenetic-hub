# Oracle Cloud WireGuard VPN + AdGuard Home (DoT) + Keenetic Split-Tunnel Rehberi

Sadece seçtiğiniz IP engelli sitelerin otomatik olarak Oracle Cloud VPN'den çıkması, geri kalan tüm trafiğin (oyun, banka, normal siteler) doğrudan ISS hattınızdan kayıpsız akması için en optimize kurulum.

## 1. Oracle Cloud Sunucusu (Ubuntu) Optimizasyonları

### a) WireGuard MTU & TCP MSS Sıkıştırma (Takılmasız Canlı Yayın İçin Kritik!)
Oracle Cloud ağ kartı varsayılan olarak `MTU 9000` (Jumbo Frame) kullanır; bu yüzden `wg0` tüneli `MTU 8920` ile açılırsa PPPoE (`MTU 1492`) hatlarında canlı yayınlar sürekli takılır.

`/etc/wireguard/wg0.conf` dosyasının `[Interface]` bölümüne mutlaka ekleyin:
```ini
MTU = 1360
PostUp = iptables -I FORWARD 1 -i wg0 -j ACCEPT; iptables -I FORWARD 1 -o wg0 -j ACCEPT; iptables -t nat -A POSTROUTING -o ens3 -j MASQUERADE; iptables -t mangle -A FORWARD -o wg0 -p tcp --tcp-flags SYN,RST SYN -j TCPMSS --clamp-mss-to-pmtu; iptables -t mangle -A FORWARD -i wg0 -p tcp --tcp-flags SYN,RST SYN -j TCPMSS --clamp-mss-to-pmtu
```

### b) Kernel BBR & 4 MB UDP Buffer
```bash
sudo tee /etc/sysctl.d/99-wireguard-tuning.conf > /dev/null << 'EOF'
net.core.default_qdisc = fq
net.ipv4.tcp_congestion_control = bbr
net.core.rmem_max = 4194304
net.core.wmem_max = 4194304
net.core.rmem_default = 1048576
net.core.wmem_default = 1048576
net.ipv4.tcp_mtu_probing = 1
EOF
sudo sysctl --system
```

## 2. AdGuard Home (DoT) En İyi Ayarlar

`/opt/AdGuardHome/AdGuardHome.yaml` içinde:
- `ratelimit: 300` *(varsayılan `20` tüm ev tek IP'den geldiği için yoğun anlarda DNS sorgusu düşürür!)*
- `upstream_mode: parallel` *(Cloudflare + Google DoH aynı anda sorgulanır, en hızlı dönen kullanılır)*
- `cache_optimistic: true`
- Önerilen filtre listesi: **HaGeZi Multi PRO** (`https://cdn.jsdelivr.net/gh/hagezi/dns-blocklists@latest/adblock/pro.txt`)

## 3. KeeneticOS 5.x Yerleşik Akıllı VPN (Split-Tunnel, 0 Ek RAM)

Keenetic'te `Wireguard0` arayüzünü oluşturup **`MTU 1360`** ve **`no ip global`** ayarladıktan sonra SSH veya CLI üzerinden:

```cli
object-group fqdn vpn-domains
object-group fqdn vpn-domains include ornek-engelli-site.com
object-group fqdn vpn-domains include ndss.keenetic.net
dns-proxy route object-group vpn-domains Wireguard0 auto
ip route 10.66.66.1 255.255.255.255 Wireguard0 auto
system configuration save
```

- `ndss.keenetic.net` eklemek, özellikle Wi-Fi Mesh genişleticilerdeki (Buddy 5 vb.) `kod 0` güncelleme hatasını tamamen çözer.
- `10.66.66.1/32` rotası sayesinde evdeyken PC/telefonda VPN açmadan doğrudan `http://10.66.66.1/` üzerinden AdGuard Home paneline girebilirsiniz.
- Hub (`:1111`) üzerindeki **Akıllı VPN** kartından tek tıkla yeni site ekleyip çıkarabilirsiniz.
