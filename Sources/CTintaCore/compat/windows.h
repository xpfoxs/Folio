#ifndef TINTA_MAC_WINDOWS_COMPAT_H
#define TINTA_MAC_WINDOWS_COMPAT_H

#include <cstdint>
#include <cstdio>
#include <ctime>
#include <cstring>

typedef uint16_t WORD;
#define sscanf_s sscanf
#define sprintf_s(buf, ...) std::snprintf(buf, sizeof(buf), __VA_ARGS__)

typedef struct _SYSTEMTIME {
    uint16_t wYear;
    uint16_t wMonth;
    uint16_t wDayOfWeek;
    uint16_t wDay;
    uint16_t wHour;
    uint16_t wMinute;
    uint16_t wSecond;
    uint16_t wMilliseconds;
} SYSTEMTIME, *PSYSTEMTIME, *LPSYSTEMTIME;

typedef struct _FILETIME {
    uint32_t dwLowDateTime;
    uint32_t dwHighDateTime;
} FILETIME, *PFILETIME, *LPFILETIME;

inline void GetSystemTime(LPSYSTEMTIME lpSystemTime) {
    if (!lpSystemTime) return;
    std::time_t now = std::time(nullptr);
    std::tm gmt{};
    gmtime_r(&now, &gmt);
    lpSystemTime->wYear = static_cast<uint16_t>(gmt.tm_year + 1900);
    lpSystemTime->wMonth = static_cast<uint16_t>(gmt.tm_mon + 1);
    lpSystemTime->wDayOfWeek = static_cast<uint16_t>(gmt.tm_wday);
    lpSystemTime->wDay = static_cast<uint16_t>(gmt.tm_mday);
    lpSystemTime->wHour = static_cast<uint16_t>(gmt.tm_hour);
    lpSystemTime->wMinute = static_cast<uint16_t>(gmt.tm_min);
    lpSystemTime->wSecond = static_cast<uint16_t>(gmt.tm_sec);
    lpSystemTime->wMilliseconds = 0;
}

inline int SystemTimeToFileTime(const SYSTEMTIME* lpSystemTime, LPFILETIME lpFileTime) {
    if (!lpSystemTime || !lpFileTime) return 0;
    if (lpSystemTime->wMonth < 1 || lpSystemTime->wMonth > 12 ||
        lpSystemTime->wDay < 1 || lpSystemTime->wDay > 31) {
        return 0;
    }
    std::tm t{};
    t.tm_year = static_cast<int>(lpSystemTime->wYear) - 1900;
    t.tm_mon = static_cast<int>(lpSystemTime->wMonth) - 1;
    t.tm_mday = static_cast<int>(lpSystemTime->wDay);
    t.tm_hour = static_cast<int>(lpSystemTime->wHour);
    t.tm_min = static_cast<int>(lpSystemTime->wMinute);
    t.tm_sec = static_cast<int>(lpSystemTime->wSecond);
    t.tm_isdst = 0;

    std::tm check = t;
    std::time_t sec = timegm(&check);
    if (sec == static_cast<std::time_t>(-1)) return 0;
    if (check.tm_year != t.tm_year || check.tm_mon != t.tm_mon || check.tm_mday != t.tm_mday) {
        return 0;
    }
    // Windows FILETIME epoch is 1601-01-01; Unix epoch is 1970-01-01 (11644473600 seconds later)
    const uint64_t ticks = (static_cast<uint64_t>(sec) + 11644473600ULL) * 10000000ULL
        + static_cast<uint64_t>(lpSystemTime->wMilliseconds) * 10000ULL;
    lpFileTime->dwLowDateTime = static_cast<uint32_t>(ticks & 0xFFFFFFFFULL);
    lpFileTime->dwHighDateTime = static_cast<uint32_t>((ticks >> 32) & 0xFFFFFFFFULL);
    return 1;
}

#endif // TINTA_MAC_WINDOWS_COMPAT_H
