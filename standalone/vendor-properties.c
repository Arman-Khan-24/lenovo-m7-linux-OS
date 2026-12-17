/* Minimal property-area compatibility for the exact stock native libraries.
 * No Android init or framework. Values reflect completed Linux hardware stages.
 */
extern int __system_property_area_init(void);
extern int __system_property_add(const char *, unsigned int, const char *, unsigned int);
extern int __system_property_get(const char *, char *);
extern unsigned int strlen(const char *);
extern int access(const char *, int);
extern int printf(const char *, ...);

int probe_main(int argc, char **argv)
{
    if (argc < 3 || argc % 2 != 1) return 64;
    if (access("/dev/__properties__/property_info", 4) != 0 ||
        access("/dev/__properties__/properties_serial", 0) == 0) {
        printf("Fresh property area and property_info required; refusing reinitialization\n");
        return 73;
    }
    for (int pair=1; pair<argc; pair+=2) if(strlen(argv[pair+1])>=92) return 64;
    int initialized = __system_property_area_init();
    printf("property area_init=%d (SELinux xattrs may be unavailable)\n", initialized);
    for (int pair = 1; pair < argc; pair += 2) {
        char value[92] = {0};
        int result = __system_property_add(argv[pair], strlen(argv[pair]), argv[pair + 1], strlen(argv[pair + 1]));
        int length = __system_property_get(argv[pair], value);
        printf("property %s add=%d read=%s\n", argv[pair], result, value);
        if (length != (int)strlen(argv[pair + 1])) return 1;
        for (int i = 0; i < length; ++i) if (value[i] != argv[pair + 1][i]) return 1;
    }
    return 0;
}
