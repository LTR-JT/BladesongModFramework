// Included inside the local service namespace, after write_result.
// No game-memory access, crash handlers, exception filters or network operations.
unsigned long long file_ticks(const FILETIME& value) {
    ULARGE_INTEGER n{}; n.LowPart=value.dwLowDateTime; n.HighPart=value.dwHighDateTime; return n.QuadPart;
}
unsigned long long process_start_ticks() {
    FILETIME created{}, exit{}, kernel{}, user{};
    require(GetProcessTimes(GetCurrentProcess(), &created, &exit, &kernel, &user)!=0,"Process identity unavailable");
    return file_ticks(created);
}
unsigned long long modified_ticks(const fs::path& path) {
    WIN32_FILE_ATTRIBUTE_DATA attributes{};
    require(GetFileAttributesExW(path.c_str(),GetFileExInfoStandard,&attributes)!=0,"File time unavailable");
    return file_ticks(attributes.ftLastWriteTime);
}
std::string bounded_read(const fs::path& path, size_t limit) {
    reject_links(path);
    std::ifstream file(path,std::ios::binary);
    require(file.is_open(),"Diagnostic input unavailable");
    std::string content(limit+1,'\0');file.read(content.data(),content.size());content.resize(size_t(file.gcount()));
    require(content.size()<=limit&&!file.bad(),"Diagnostic input size limit");return content;
}
std::string utc_now() {
    SYSTEMTIME t{};GetSystemTime(&t);char text[32];
    sprintf_s(text,"%04u-%02u-%02uT%02u:%02u:%02uZ",t.wYear,t.wMonth,t.wDay,t.wHour,t.wMinute,t.wSecond);return text;
}
std::string ue4ss_version() {
    HMODULE module=GetModuleHandleW(L"UE4SS.dll");if(!module)return "unknown";
    wchar_t path[32768];if(!GetModuleFileNameW(module,path,32768))return "unknown";
    DWORD ignored=0,size=GetFileVersionInfoSizeW(path,&ignored);if(!size||size>1048576)return "unknown";
    std::vector<char> buffer(size);if(!GetFileVersionInfoW(path,0,size,buffer.data()))return "unknown";
    VS_FIXEDFILEINFO* info=nullptr;UINT length=0;
    if(!VerQueryValueW(buffer.data(),L"\\",reinterpret_cast<void**>(&info),&length)||length<sizeof(*info))return "unknown";
    return std::to_string(HIWORD(info->dwFileVersionMS))+'.'+std::to_string(LOWORD(info->dwFileVersionMS))+'.'+std::to_string(HIWORD(info->dwFileVersionLS))+'.'+std::to_string(LOWORD(info->dwFileVersionLS));
}
std::string diagnostics_inventory(const fs::path& root) {
    auto mods=root.parent_path();reject_links(mods);
    std::string configuration;
    if(fs::exists(mods/L"mods.txt"))configuration=bounded_read(mods/L"mods.txt",1048576);
    std::vector<fs::path> folders;
    for(const auto& entry:fs::directory_iterator(mods)) {
        if(folders.size()>=512)break;
        auto name=entry.path().filename().u8string();
        if(name=="shared"||!std::regex_match(name,std::regex("[A-Za-z0-9_-]{1,64}")))continue;
        DWORD flags=GetFileAttributesW(entry.path().c_str());
        if(flags==INVALID_FILE_ATTRIBUTES||flags&FILE_ATTRIBUTE_REPARSE_POINT||!(flags&FILE_ATTRIBUTE_DIRECTORY))continue;
        folders.push_back(entry.path());
    }
    std::sort(folders.begin(),folders.end());std::string result="[";bool first=true;
    for(const auto& folder:folders) {
        std::string name=folder.filename().u8string(),metadata;
        for(const auto* manifest:{L"mod.json",L"bmf-manifest.json",L"bmf-installed.json"}) {
            try {if(fs::exists(folder/manifest)){metadata=bounded_read(folder/manifest,65536);break;}}catch(...){}
        }
        bool marker=fs::exists(folder/L"enabled.txt");
        std::string enabled=marker?"true":"\"unknown\"",configured="\"unknown\"";
        std::smatch match;
        if(std::regex_search(configuration,match,std::regex("(?:^|[\\r\\n])[ \\t]*"+name+"[ \\t]*:[ \\t]*([01])(?:[ \\t]*(?:;[^\\r\\n]*)?)(?:[\\r\\n]|$)")))
            configured=match[1]=="1"?"true":"false";
        if(configured!="\"unknown\"")enabled=marker&&configured=="false"?"\"conflicting enablement signals\"":configured;
        if(!first)result+=',';first=false;
        result+="{\"folder\":"+quote(name)+",\"enabled\":"+enabled+",\"enabled_marker\":"+(marker?"true":"false")+",\"mods_txt_enabled\":"+configured;
        if(!metadata.empty())result+=",\"metadata_json\":"+quote(metadata);
        result+='}';require(result.size()<900000,"Mod inventory size limit");
    }
    return "{\"status\":\"complete\",\"mods\":"+result+"]}";
}
fs::path game_saved_directory() {
    wchar_t local[32768];DWORD size=GetEnvironmentVariableW(L"LOCALAPPDATA",local,32768);
    require(size&&size<32768,"Local application data unavailable");
    return fs::path(local)/L"Bladesong/Saved";
}
// Only associate a crash with the same PID and a fresh, pre-crash heartbeat.
// The process creation time disambiguates PID reuse. Never edit engine XML/logs.
size_t attach_crash_diagnostics(const fs::path& sessions,const fs::path& crashes) {
    if(!fs::exists(crashes))return 0;reject_links(crashes);
    std::vector<fs::path> snapshots;
    size_t visited=0;
    for(const auto& entry:fs::directory_iterator(sessions)) {
        if(++visited>4096)break;
        if(std::regex_match(entry.path().filename().u8string(),std::regex("session_[0-9]+_[0-9]+\\.json")))snapshots.push_back(entry.path());
    }
    std::sort(snapshots.begin(),snapshots.end(),[](const fs::path&a,const fs::path&b){
        std::error_code ea,eb;auto ta=fs::last_write_time(a,ea),tb=fs::last_write_time(b,eb);
        return ea||eb?a.filename()>b.filename():ta>tb;
    });
    if(snapshots.size()>256)snapshots.resize(256);
    size_t attached=0;visited=0;
    for(const auto& entry:fs::directory_iterator(crashes)) {
        if(++visited>512)break;
        try {
            auto folder=entry.path();reject_links(folder);
            if(!fs::is_directory(folder)||folder.filename().wstring().find(L"UECC-")!=0)continue;
            auto target=folder/L"BMF_ModDiagnostics.json";
            if(fs::exists(target))continue;
            auto xml_path=folder/L"CrashContext.runtime-xml";
            auto xml=bounded_read(xml_path,2097152);std::smatch pid_match,seconds_match;
            if(!std::regex_search(xml,pid_match,std::regex("<ProcessId>([0-9]+)</ProcessId>")))continue;
            auto crash_time=modified_ticks(xml_path);
            for(const auto& snapshot:snapshots) {
                std::smatch session;auto name=snapshot.filename().u8string();
                if(!std::regex_match(name,session,std::regex("session_([0-9]+)_([0-9]+)\\.json"))||session[1]!=pid_match[1])continue;
                auto started=std::stoull(session[2]);auto heartbeat=modified_ticks(snapshot);
                const unsigned long long second=10000000ULL;
                if(crash_time<started||crash_time+2*second<heartbeat||crash_time>heartbeat+180*second)continue;
                if(!std::regex_search(xml,seconds_match,std::regex("<SecondsSinceStart>([0-9]+)</SecondsSinceStart>")))continue;
                auto elapsed=(crash_time-started)/second;auto seconds=std::stoull(seconds_match[1]);
                if(elapsed+120<seconds||seconds+120<elapsed)continue;
                auto txt=snapshot;txt.replace_extension(L".txt");
                auto json=bounded_read(snapshot,1048576);auto human=bounded_read(txt,524288);
                write_result(folder/L"BMF_ModDiagnostics.txt",human);write_result(target,json);++attached;break;
            }
        }catch(...){} // A partial/locked/unrelated crash report cannot break startup.
    }
    return attached;
}
std::string save_crash_diagnostics(const Job& job) {
    auto input=job.root/(job.id+L".diagnostics.json");auto text_input=job.root/(job.id+L".diagnostics.txt");
    auto json=bounded_read(input,900000);auto text=bounded_read(text_input,524288);
    require(!json.empty()&&json.front()=='{',"Invalid diagnostics object");
    auto sessions=job.root/L"Data/crash-diagnostics";reject_links(sessions);fs::create_directories(sessions);
    auto started=process_start_ticks();auto pid=GetCurrentProcessId();
    auto session=L"session_"+std::to_wstring(pid)+L"_"+std::to_wstring(started);
    auto timestamp=utc_now();auto ue4ss=ue4ss_version();
    auto wrapped="{\"session\":{\"process_id\":"+std::to_string(pid)+",\"process_creation_ticks\":\""+std::to_string(started)+"\",\"snapshot_utc\":"+quote(timestamp)+",\"ue4ss_file_version\":"+quote(ue4ss)+"},\"diagnostics\":"+json+'}';
    auto human="Session process ID: "+std::to_string(pid)+"\nSnapshot UTC: "+timestamp+"\nUE4SS file version: "+ue4ss+"\n"+text;
    write_result(sessions/(session+L".json"),wrapped);write_result(sessions/(session+L".txt"),human);
    size_t attached=0;bool saved_copy=false;std::string saved_stage="local-appdata";
    try {
        auto saved=game_saved_directory();auto logs=saved/L"Logs";saved_stage="directory";reject_links(logs);fs::create_directories(logs);
        saved_stage="json";write_result(logs/L"BMF_ModDiagnostics.json",wrapped);
        saved_stage="text";write_result(logs/L"BMF_ModDiagnostics.txt",human);saved_copy=true;saved_stage="complete";
        static bool reconciled=false;
        if(!reconciled){attached=attach_crash_diagnostics(sessions,saved/L"Crashes");reconciled=true;}
    }catch(...){}
    DeleteFileW(input.c_str());DeleteFileW(text_input.c_str());
    return "{\"status\":\"complete\",\"saved_logs_copy\":"+std::string(saved_copy?"true":"false")+",\"saved_logs_stage\":"+quote(saved_stage)+",\"attached_crashes\":"+std::to_string(attached)+'}';
}
