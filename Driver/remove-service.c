#include <SystemConfiguration/SystemConfiguration.h>
#include <stdio.h>
#include <unistd.h>
static int remove_service(SCPreferencesRef prefs) {
    SCNetworkSetRef set = SCNetworkSetCopyCurrent(prefs);
    CFArrayRef all = SCNetworkServiceCopyAll(prefs);
    if (!set || !all) return 1;
    SCNetworkServiceRef target = NULL;
    for (CFIndex i=0; i<CFArrayGetCount(all); i++) {
        SCNetworkServiceRef s=(SCNetworkServiceRef)CFArrayGetValueAtIndex(all,i);
        SCNetworkInterfaceRef iface=SCNetworkServiceGetInterface(s);
        CFStringRef dev=iface?SCNetworkInterfaceGetBSDName(iface):NULL;
        CFStringRef name=SCNetworkServiceGetName(s);
        if (!dev || !CFEqual(dev,CFSTR("feth0"))) continue;
        if (!name || !CFEqual(name,CFSTR("AX88179 (Edimax)")) || target) return 2;
        target=s;
    }
    if (!target) return 0;
    if (!SCNetworkSetRemoveService(set,target) || !SCNetworkServiceRemove(target)) return 3;
    return 0;
}
#ifndef AUDIT_TEST
int main(void) {
    if (geteuid()!=0) return 1;
    SCPreferencesRef prefs=SCPreferencesCreate(NULL, CFSTR("Remove isolated Edimax service"), NULL);
    if (!prefs || !SCPreferencesLock(prefs,true)) return 2;
    int rc=remove_service(prefs);
    if (!rc && (!SCPreferencesCommitChanges(prefs) || !SCPreferencesApplyChanges(prefs))) rc=4;
    SCPreferencesUnlock(prefs);
    CFRelease(prefs);
    return rc;
}
#endif
