# Manager can read registered launch metadata, never browser profiles.
whitelist /usr/share/webnest-registry
read-only /usr/share/webnest-registry
# The manager alone receives the dedicated registrar methods.
dbus-system.call org.webnest.Registrar1=org.webnest.Registrar1.Add@/org/webnest/Registrar1
dbus-system.call org.webnest.Registrar1=org.webnest.Registrar1.Sync@/org/webnest/Registrar1
dbus-system.call org.webnest.Registrar1=org.webnest.Registrar1.Remove@/org/webnest/Registrar1
dbus-system.call org.webnest.Registrar1=org.webnest.Registrar1.Configure@/org/webnest/Registrar1
dbus-system.call org.webnest.Registrar1=org.webnest.Registrar1.SetIcon@/org/webnest/Registrar1
dbus-system.call org.webnest.Registrar1=org.webnest.Registrar1.ClearData@/org/webnest/Registrar1
dbus-system.call org.webnest.Registrar1=org.webnest.Registrar1.Erase@/org/webnest/Registrar1
dbus-system.call org.webnest.Registrar1=org.webnest.Registrar1.SetStartUrl@/org/webnest/Registrar1
dbus-system.call org.webnest.Registrar1=org.webnest.Registrar1.SetLanguage@/org/webnest/Registrar1
