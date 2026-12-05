"""Exercise SpawnMaster's production watch matching and HasSpawn member."""
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
PLUGIN = ROOT / 'plugins/MQ2SpawnMaster/MQ2SpawnMaster.cpp'


class SpawnMasterQuery(unittest.TestCase):
    @unittest.skipUnless(PLUGIN.exists() and shutil.which('g++'), 'requires SpawnMaster sources and g++')
    def test_query_without_up_list_or_target(self):
        source = PLUGIN.read_text()
        start = source.index('bool IsWatchedSpawn(')
        matching = source[start:source.index('\ntemplate<unsigned int _Size>VOID AddSpawnToUpList', start)]
        start = source.index('\n\t\tcase HasSpawn:') + len('\n\t\tcase HasSpawn:')
        member = source[start:source.index('\n\n\t\t}', start)]
        stub = r'''
#include <array>
#include <cassert>
#include <cstdlib>
#include <cstring>
#include <list>
constexpr int MAX_STRING=2048, SPAWN_CORPSE=2;
struct PlayerClient { int Type=1; char DisplayedName[64]="Black Fang"; } mob;
using PSPAWNINFO=PlayerClient*;
using PCHAR=char*;
struct _SEARCH_STRINGS { char SearchString[MAX_STRING]; char SearchSound[MAX_STRING]; };
std::list<_SEARCH_STRINGS> SearchStrings;
std::list<int> SpawnUpList;
void strcpy_s(char* d,size_t n,const char* s) { assert(strlen(s)<n); strcpy(d,s); }
bool MaybeExactCompare(const char* a,const char* b) { return strstr(a,b)!=nullptr; }
int GetIntFromString(const char* s,int fallback) {
    char* end; long n=strtol(s,&end,10); return end!=s && !*end ? n : fallback;
}
PlayerClient* GetSpawnByID(int id) { return id==500 ? &mob : nullptr; }
PlayerClient* GetSpawnByName(const char* s) { return !strcmp(s,mob.DisplayedName) ? &mob : nullptr; }
namespace mq::datatypes { constexpr int pBoolType=1; }
struct Buffer : std::array<char,MAX_STRING> { operator char*() { return data(); } } DataTypeTemp;
struct Result { int Type=0; bool value=false; void Set(bool b) { value=b; } };
'''
        checks = r'''
bool query(const char* index, bool* available=nullptr) {
    char Index[MAX_STRING]; strcpy_s(Index,sizeof(Index),index);
    Result Dest; bool ok=HasSpawn(Index,Dest);
    if (available) *available=ok;
    return ok && Dest.value;
}
int main() {
    SearchStrings.push_back({"#Black Fang", ""});
    assert(SpawnUpList.empty());
    assert(query("500")); // Works for a present watched spawn without historical tracking.
    assert(query("Black Fang"));
    strcpy_s(mob.DisplayedName,sizeof(mob.DisplayedName),"Sergeant Voldeyen");
    bool available=false;
    assert(!query("500",&available) && available); // A real FALSE, not unavailable data.
    SearchStrings.push_back({"#Sergeant Voldeyen", ""});
    assert(query("500")); // User edits take effect through the plugin list.
    SearchStrings.clear(); assert(!query("500",&available) && available);
    SearchStrings.push_back({"#Sergeant Voldeyen", ""});
    mob.Type=SPAWN_CORPSE; assert(!query("500")); mob.Type=1;
    assert(!query("999",&available) && !available);
    assert(!query("",&available) && !available);
}
'''
        with tempfile.TemporaryDirectory(prefix='mq-spawnmaster-') as directory:
            cpp = Path(directory) / 'query.cpp'
            exe = Path(directory) / 'query'
            cpp.write_text(stub + matching + '\nbool HasSpawn(char* Index, Result& Dest)\n' + member + checks)
            subprocess.run(['g++', '-std=c++17', '-Wall', '-Wextra', '-Werror',
                            str(cpp), '-o', str(exe)], check=True)
            subprocess.run([str(exe)], check=True)


if __name__ == '__main__':
    unittest.main()
