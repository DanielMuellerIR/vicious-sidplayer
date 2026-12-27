#define NOMINMAX
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <roapi.h>
#include <systemmediatransportcontrolsinterop.h>
#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.Media.h>
#include <algorithm>
#include <deque>
#include <memory>
#include <mutex>

namespace {
using namespace winrt::Windows::Media;
using winrt::Windows::Foundation::TimeSpan;

// WinRT kann auf fremden Threads melden. Die GUI holt Befehle im Qt-Thread
// ab und verwendet denselben Transport wie Schaltflächen und Tastenkürzel.
struct Commands {
    std::mutex lock;
    std::deque<std::pair<int, double>> pending;
    void push(int command, double position = 0) {
        const std::lock_guard guard(lock);
        if (pending.size() < 64) pending.emplace_back(command, position);
    }
};

struct Session {
    std::shared_ptr<Commands> queue = std::make_shared<Commands>();
    SystemMediaTransportControls controls{nullptr};
    SystemMediaTransportControls::ButtonPressed_revoker pressed;
    SystemMediaTransportControls::PlaybackPositionChangeRequested_revoker seek;
    std::wstring title, author;

    explicit Session(HWND window) {
        auto factory = winrt::get_activation_factory<SystemMediaTransportControls, ISystemMediaTransportControlsInterop>();
        winrt::check_hresult(factory->GetForWindow(window, winrt::guid_of<ISystemMediaTransportControls>(),
                                                 winrt::put_abi(controls)));
        controls.IsPlayEnabled(true);
        controls.IsPauseEnabled(true);
        controls.IsStopEnabled(true);
        controls.IsNextEnabled(true);
        controls.IsPreviousEnabled(true);
        pressed = controls.ButtonPressed(winrt::auto_revoke, [q = queue](const auto &, const auto &args) {
            switch (args.Button()) {
                case SystemMediaTransportControlsButton::Play: q->push(1); break;
                case SystemMediaTransportControlsButton::Pause: q->push(2); break;
                case SystemMediaTransportControlsButton::Stop: q->push(3); break;
                case SystemMediaTransportControlsButton::Next: q->push(4); break;
                case SystemMediaTransportControlsButton::Previous: q->push(5); break;
                default: break;
            }
        });
        seek = controls.PlaybackPositionChangeRequested(winrt::auto_revoke,
            [q = queue](const auto &, const auto &args) {
                q->push(6, std::chrono::duration<double>(args.RequestedPlaybackPosition()).count());
            });
        controls.IsEnabled(true);
    }
    ~Session() { try { controls.IsEnabled(false); } catch (...) {} }
};
}

extern "C" __declspec(dllexport) Session *media_open(HWND hwnd) noexcept {
    if (FAILED(RoInitialize(RO_INIT_SINGLETHREADED))) return nullptr;
    try { return new Session(hwnd); }
    catch (...) { RoUninitialize(); return nullptr; }
}

extern "C" __declspec(dllexport) void media_close(Session *session) noexcept {
    delete session;
    RoUninitialize();
}

extern "C" __declspec(dllexport) int media_next(Session *session, double *position) {
    auto &queue = *session->queue;
    std::lock_guard guard(queue.lock);
    if (queue.pending.empty()) return 0;
    auto [command, seconds] = queue.pending.front();
    queue.pending.pop_front();
    *position = seconds;
    return command;
}

extern "C" __declspec(dllexport) void media_update(Session *s, int state, const wchar_t *title,
        const wchar_t *author, double elapsed, double duration) noexcept {
    try {
        if (s->title != title || s->author != author) {
            auto display = s->controls.DisplayUpdater();
            display.Type(MediaPlaybackType::Music);
            display.MusicProperties().Title(title);
            display.MusicProperties().Artist(author);
            display.Update();
            s->title = title;
            s->author = author;
        }
        s->controls.PlaybackStatus(state == 2 ? MediaPlaybackStatus::Playing :
                                   state == 1 ? MediaPlaybackStatus::Paused : MediaPlaybackStatus::Stopped);
        if (duration > 0 && duration < 9e11 && elapsed >= 0) {
            SystemMediaTransportControlsTimelineProperties timeline;
            const auto end = TimeSpan{static_cast<int64_t>(duration * 1e7)};
            timeline.StartTime(TimeSpan{});
            timeline.MinSeekTime(TimeSpan{});
            timeline.EndTime(end);
            timeline.MaxSeekTime(end);
            timeline.Position(TimeSpan{static_cast<int64_t>(std::min(elapsed, duration) * 1e7)});
            s->controls.UpdateTimelineProperties(timeline);
        }
    } catch (...) {
        // Ein Wechsel der Windows-Sitzung darf die Audioausgabe nicht unterbrechen.
    }
}
