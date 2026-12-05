"""Exercise production IsNamed/CleanupName without loading the game client."""
import re
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


class NamedClassification(unittest.TestCase):
    @unittest.skipUnless(shutil.which('g++'), 'requires g++')
    def test_native_classifier(self):
        source = (ROOT / 'src/main/MQ2Utilities.cpp').read_text()
        named = source[source.index('bool IsNamed(SPAWNINFO*'):source.index('\nchar* FormatSearchSpawn(')]
        start = source.index('char* CleanupName(char*')
        cleanup = source[start:source.index('\n// ***************************************************************************', start)]
        classes = sorted(set(re.findall(r'case (Class_\w+):', named)))
        stub = r'''
#include <cassert>
#include <cctype>
#include <cstdio>
#include <cstring>
#include <strings.h>
constexpr int MAX_STRING = 2048, NPC = 1, GM_First = 100, GM_Last = 115;
struct SPAWNINFO {
    char Name[256] = {}, Lastname[64] = {};
    int type = NPC, classId = 1;
    bool targetable = true;
    int GetClass() const { return classId; }
};
struct Zone { char ShortName[64] = {}; } zone;
Zone* pZoneInfo = &zone;
bool gUseNewNamedTest = false;
int GetSpawnType(SPAWNINFO* s) { return s->type; }
bool IsTargetable(SPAWNINFO* s) { return s->targetable; }
int _stricmp(const char* a, const char* b) { return strcasecmp(a,b); }
int _strnicmp(const char* a, const char* b, size_t n) { return strncasecmp(a,b,n); }
char* strtok_s(char* a, const char* b, char** c) { return strtok_r(a,b,c); }
void strcpy_s(char* a, size_t n, const char* b) { assert(strlen(b)<n); strcpy(a,b); }
template<size_t N> void strcpy_s(char (&a)[N], const char* b) { strcpy_s(a,N,b); }
template<size_t N, typename... A> void sprintf_s(char (&a)[N], const char* f, A... args) { snprintf(a,N,f,args...); }
'''
        checks = r'''
int main() {
    SPAWNINFO s;
    strcpy_s(zone.ShortName,"kaeltwo");
    const char* rares[] = {"Black_Fang00", "Direfang00", "Drendar_Blackblade00",
        "Fjokar_Frozenshard00", "Irrek_Bloodfist00", "Kallis_Stormcaller00",
        "Keldor_Dek`Torek00", "Klraggek_the_Slayer00", "Velden_Dragonbane00",
        "Vkjen_Thunderslayer00", "#Black_Fang00", "black_fang01"};
    const char* ordinary[] = {"Legionnaire_Blizzardwalker00", "Sergeant_Voldeyen00",
        "Sergeant_Boryek00", "Adjutant_Skjell00", "Sentinel_Nellenar00",
        "a_storm_giant_soldier00", "A_frost_giant_lord00", "An_ice_giant00"};
    for (bool mode : {false,true}) {
        gUseNewNamedTest = mode;
        for (auto name : rares) { strcpy_s(s.Name,name); assert(IsNamed(&s)); }
        for (auto name : ordinary) { strcpy_s(s.Name,name); assert(!IsNamed(&s)); }
        strcpy_s(s.Name,"Black_Fang00");
        s.targetable=false; assert(!IsNamed(&s)); s.targetable=true;
        s.type=0; assert(!IsNamed(&s)); s.type=NPC;
        s.classId=Class_Merchant; assert(!IsNamed(&s));
        s.classId=GM_First; assert(!IsNamed(&s)); s.classId=1;
        assert(!IsNamed(nullptr));
        for (auto shortName : {"kael","kaelshard","eastwastestwo"}) {
            strcpy_s(zone.ShortName,shortName);
            strcpy_s(s.Name,"Sergeant_Voldeyen00"); assert(IsNamed(&s));
            strcpy_s(s.Name,"a_storm_giant_soldier00"); assert(!IsNamed(&s));
        }
        pZoneInfo=nullptr; strcpy_s(s.Name,"#Some_Named00"); assert(IsNamed(&s));
        pZoneInfo=&zone; strcpy_s(zone.ShortName,"kaeltwo");
    }
}
'''
        with tempfile.TemporaryDirectory(prefix='mq-named-') as directory:
            cpp = Path(directory) / 'named.cpp'
            exe = Path(directory) / 'named'
            cpp.write_text('#include <initializer_list>\n' + stub +
                           '\nenum { ServiceBase=200, ' + ', '.join(classes) + ' };\n' + cleanup + named + checks)
            subprocess.run(['g++', '-std=c++17', '-Wall', '-Wextra', '-Werror',
                            '-Wno-implicit-fallthrough',
                            str(cpp), '-o', str(exe)], check=True)
            subprocess.run([str(exe)], check=True)


if __name__ == '__main__':
    unittest.main()
