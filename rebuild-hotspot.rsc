:log info "=== hotspot rebuild starting ==="

/ip pool
add name=hs-pool ranges=192.168.88.10-192.168.88.254

/ip hotspot profile
add name=hsprof1 hotspot-address=192.168.88.1 html-directory=hotspot login-by=http-pap dns-name=wifi.ulrich use-radius=no

/ip dhcp-server
add name=dhcp1 interface=bridge address-pool=hs-pool disabled=no

/ip dhcp-server network
add address=192.168.88.0/24 gateway=192.168.88.1 dns-server=192.168.88.1

/ip hotspot
add name=hotspot1 interface=bridge address-pool=hs-pool profile=hsprof1 disabled=no

/ip firewall nat
add chain=srcnat action=masquerade src-address=192.168.88.0/24 comment="masquerade hotspot network"

/ip hotspot ip-binding
add mac-address=98:59:7A:46:D4:17 type=bypassed comment="admin PC - never captured"

:local onLoginScript ":local u \$user;:local uid [/ip hotspot user find where name=\$u];:local cmt [/ip hotspot user get \$uid comment];:if ([:pick \$cmt 0 5] = \"PEND:\") do={:local mins [:pick \$cmt 5 [:len \$cmt]];/ip hotspot user set \$uid comment=(\"MIN:\" . \$mins)}"

/ip hotspot user profile
add name=tier-2h shared-users=1 on-login=$onLoginScript
add name=tier-12h shared-users=1 on-login=$onLoginScript
add name=tier-24h shared-users=1 on-login=$onLoginScript
add name=tier-7j shared-users=1 on-login=$onLoginScript
add name=tier-30j shared-users=1 on-login=$onLoginScript

/system scheduler add name=ticket-expiry-check interval=15m on-event=":foreach uid in=[/ip hotspot user find where comment~\"^MIN:\"] do={:local cmt [/ip hotspot user get \$uid comment];:local mins [:tonum [:pick \$cmt 4 [:len \$cmt]]];:set mins (\$mins - 15);:if (\$mins <= 0) do={:local uname [/ip hotspot user get \$uid name];/ip hotspot active remove [find user=\$uname];/ip hotspot user set \$uid disabled=yes comment=\"EXPIRED\"} else={/ip hotspot user set \$uid comment=(\"MIN:\" . \$mins)}}"

/ip hotspot user
add name=100001 password=100001 profile=tier-2h comment="PEND:120"
add name=100002 password=100002 profile=tier-2h comment="PEND:120"
add name=100003 password=100003 profile=tier-2h comment="PEND:120"
add name=100004 password=100004 profile=tier-2h comment="PEND:120"
add name=100005 password=100005 profile=tier-2h comment="PEND:120"
add name=100006 password=100006 profile=tier-2h comment="PEND:120"
add name=100007 password=100007 profile=tier-2h comment="PEND:120"
add name=100008 password=100008 profile=tier-2h comment="PEND:120"
add name=100009 password=100009 profile=tier-2h comment="PEND:120"
add name=100010 password=100010 profile=tier-2h comment="PEND:120"
add name=200001 password=200001 profile=tier-12h comment="PEND:720"
add name=200002 password=200002 profile=tier-12h comment="PEND:720"
add name=200003 password=200003 profile=tier-12h comment="PEND:720"
add name=200004 password=200004 profile=tier-12h comment="PEND:720"
add name=200005 password=200005 profile=tier-12h comment="PEND:720"
add name=200006 password=200006 profile=tier-12h comment="PEND:720"
add name=200007 password=200007 profile=tier-12h comment="PEND:720"
add name=200008 password=200008 profile=tier-12h comment="PEND:720"
add name=200009 password=200009 profile=tier-12h comment="PEND:720"
add name=200010 password=200010 profile=tier-12h comment="PEND:720"
add name=300001 password=300001 profile=tier-24h comment="PEND:1440"
add name=300002 password=300002 profile=tier-24h comment="PEND:1440"
add name=300003 password=300003 profile=tier-24h comment="PEND:1440"
add name=300004 password=300004 profile=tier-24h comment="PEND:1440"
add name=300005 password=300005 profile=tier-24h comment="PEND:1440"
add name=300006 password=300006 profile=tier-24h comment="PEND:1440"
add name=300007 password=300007 profile=tier-24h comment="PEND:1440"
add name=300008 password=300008 profile=tier-24h comment="PEND:1440"
add name=300009 password=300009 profile=tier-24h comment="PEND:1440"
add name=300010 password=300010 profile=tier-24h comment="PEND:1440"
add name=400001 password=400001 profile=tier-7j comment="PEND:10080"
add name=400002 password=400002 profile=tier-7j comment="PEND:10080"
add name=400003 password=400003 profile=tier-7j comment="PEND:10080"
add name=400004 password=400004 profile=tier-7j comment="PEND:10080"
add name=400005 password=400005 profile=tier-7j comment="PEND:10080"
add name=400006 password=400006 profile=tier-7j comment="PEND:10080"
add name=400007 password=400007 profile=tier-7j comment="PEND:10080"
add name=400008 password=400008 profile=tier-7j comment="PEND:10080"
add name=400009 password=400009 profile=tier-7j comment="PEND:10080"
add name=400010 password=400010 profile=tier-7j comment="PEND:10080"
add name=500001 password=500001 profile=tier-30j comment="PEND:43200"
add name=500002 password=500002 profile=tier-30j comment="PEND:43200"
add name=500003 password=500003 profile=tier-30j comment="PEND:43200"
add name=500004 password=500004 profile=tier-30j comment="PEND:43200"
add name=500005 password=500005 profile=tier-30j comment="PEND:43200"
add name=500006 password=500006 profile=tier-30j comment="PEND:43200"
add name=500007 password=500007 profile=tier-30j comment="PEND:43200"
add name=500008 password=500008 profile=tier-30j comment="PEND:43200"
add name=500009 password=500009 profile=tier-30j comment="PEND:43200"
add name=500010 password=500010 profile=tier-30j comment="PEND:43200"

:log info "=== hotspot rebuild finished ==="
