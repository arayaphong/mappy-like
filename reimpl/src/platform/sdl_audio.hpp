#ifndef MAPPY_REIMPL_SDL_AUDIO_HPP
#define MAPPY_REIMPL_SDL_AUDIO_HPP

#include <SDL.h>

#include <cstddef>
#include <cstdint>
#include <filesystem>
#include <string>
#include <unordered_map>
#include <vector>

namespace mappy {

// Lightweight multi-voice WAV mixer built directly on SDL2 audio (no SDL_mixer required).
// Plays 48 kHz mono 16-bit PCM clips from `assets/audio/<name>.wav`.
class SdlAudio {
public:
    SdlAudio() = default;
    ~SdlAudio();

    SdlAudio(const SdlAudio&) = delete;
    SdlAudio& operator=(const SdlAudio&) = delete;

    // Open audio output device. Returns false with a diagnostic message if unavailable;
    // callers may treat audio failure as non-fatal and keep running silently.
    bool init(const std::filesystem::path& assets_dir, std::string& error);

    void play(const std::string& name);
    void play_loop(const std::string& name);
    void stop(const std::string& name);
    void stop_all();
    void set_paused(bool paused);
    bool is_paused() const { return paused_; }

private:
    struct SoundClip {
        std::vector<uint8_t> pcm;  // converted to device format (48 kHz, AUDIO_S16LSB, mono)
    };

    struct ActiveVoice {
        const SoundClip* clip = nullptr;
        std::size_t byte_pos = 0;
        std::string name;
        bool loop = false;
    };

    static void audio_callback(void* userdata, Uint8* stream, int len);
    void mix_audio(Uint8* stream, int len);
    const SoundClip* get_or_load(const std::string& name);

    SDL_AudioDeviceID device_ = 0;
    bool paused_ = false;
    SDL_AudioSpec spec_{};
    std::filesystem::path assets_dir_;
    std::unordered_map<std::string, SoundClip> clips_;
    std::vector<ActiveVoice> voices_;
};

}  // namespace mappy

#endif  // MAPPY_REIMPL_SDL_AUDIO_HPP
