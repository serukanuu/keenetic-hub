#!/opt/bin/sh
echo "KAYNAK CIHAZ    -> HEDEF IP         :PORT  (PROTO)"
echo "---------------------------------------------------"
awk '
/192\.168\.1\./ {
  proto=$3; src=""; dst=""; dport=""
  for(i=1;i<=NF;i++){
    if($i~/^src=/ && src=="") src=substr($i,5)
    if($i~/^dst=/ && dst=="") dst=substr($i,5)
    if($i~/^dport=/ && dport=="") dport=substr($i,7)
  }
  if(src~/^192\.168\.1\./ && dst!~/^192\.168\.1\./ && dst!~/^224\./ && dst!~/^239\./ && dst!~/^255\./)
    printf "%-15s -> %-16s :%-5s (%s)\n", src, dst, dport, proto
}
' /proc/net/nf_conntrack 2>/dev/null | sort -u | head -n 45
