#include "platform/sdl_audio.hpp"

#include <algorithm>
#include <cstring>
#include <iostream>

namespace mappy {

SdlAudio::~SdlAudio() {
    if (device_ != 0) {
        SDL_CloseAudioDevice(device_);
        device_ = 0;
    }
}

bool SdlAudio::init(const std::filesystem::path& assets_dir, std::string& error) {
    assets_dir_ = assets_dir;

    SDL_AudioSpec want{};
    want.freq = 48000;
    want.format = AUDIO_S16LSB;
    want.channels = 1;
    want.samples = 512;
    want.callback = &SdlAudio::audio_callback;
    want.userdata = this;

    device_ = SDL_OpenAudioDevice(nullptr, 0, &want, &spec_, 0);
    if (device_ == 0) {
        error = std::string("SDL_OpenAudioDevice failed: ") + SDL_GetError();
        return false;
    }
    SDL_PauseAudioDevice(device_, 0);
    return true;
}

const SdlAudio::SoundClip* SdlAudio::get_or_load(const std::string& name) {
    if (name.empty()) {
        return nullptr;
    }
    auto it = clips_.find(name);
    if (it != clips_.end()) {
        return it->second.pcm.empty() ? nullptr : &it->second;
    }

    const auto wav_path = assets_dir_ / "audio" / (name + ".wav");
    SDL_AudioSpec wav_spec{};
    Uint8* wav_buf = nullptr;
    Uint32 wav_len = 0;
    if (!SDL_LoadWAV(wav_path.c_str(), &wav_spec, &wav_buf, &wav_len)) {
        std::cerr << "SdlAudio: failed to load " << wav_path << ": " << SDL_GetError() << "\n";
        clips_.emplace(name, SoundClip{});
        return nullptr;
    }

    SoundClip clip;
    if (wav_spec.freq == spec_.freq && wav_spec.format == spec_.format
        && wav_spec.channels == spec_.channels) {
        clip.pcm.assign(wav_buf, wav_buf + wav_len);
    } else {
        SDL_AudioCVT cvt{};
        if (SDL_BuildAudioCVT(&cvt, wav_spec.format, wav_spec.channels, wav_spec.freq,
                              spec_.format, spec_.channels, spec_.freq) < 0) {
            std::cerr << "SdlAudio: SDL_BuildAudioCVT failed for " << wav_path
                      << ": " << SDL_GetError() << "\n";
            SDL_FreeWAV(wav_buf);
            clips_.emplace(name, SoundClip{});
            return nullptr;
        }
        clip.pcm.resize(static_cast<std::size_t>(wav_len) * static_cast<std::size_t>(cvt.len_mult));
        std::memcpy(clip.pcm.data(), wav_buf, wav_len);
        cvt.buf = clip.pcm.data();
        cvt.len = static_cast<int>(wav_len);
        if (SDL_ConvertAudio(&cvt) != 0) {
            std::cerr << "SdlAudio: SDL_ConvertAudio failed for " << wav_path
                      << ": " << SDL_GetError() << "\n";
            SDL_FreeWAV(wav_buf);
            clips_.emplace(name, SoundClip{});
            return nullptr;
        }
        clip.pcm.resize(static_cast<std::size_t>(cvt.len_cvt));
    }
    SDL_FreeWAV(wav_buf);

    auto [ins_it, _] = clips_.emplace(name, std::move(clip));
    return ins_it->second.pcm.empty() ? nullptr : &ins_it->second;
}

void SdlAudio::play(const std::string& name) {
    if (device_ == 0) {
        return;
    }
    const SoundClip* clip = get_or_load(name);
    if (!clip) {
        return;
    }
    SDL_LockAudioDevice(device_);
    voices_.push_back(ActiveVoice{clip, 0, name, false});
    SDL_UnlockAudioDevice(device_);
}

void SdlAudio::play_loop(const std::string& name) {
    if (device_ == 0) {
        return;
    }
    const SoundClip* clip = get_or_load(name);
    if (!clip) {
        return;
    }
    SDL_LockAudioDevice(device_);
    for (const ActiveVoice& v : voices_) {
        if (v.loop && v.name == name) {
            SDL_UnlockAudioDevice(device_);
            return;
        }
    }
    voices_.push_back(ActiveVoice{clip, 0, name, true});
    SDL_UnlockAudioDevice(device_);
}

void SdlAudio::stop(const std::string& name) {
    if (device_ == 0) {
        return;
    }
    SDL_LockAudioDevice(device_);
    voices_.erase(
        std::remove_if(voices_.begin(), voices_.end(),
                       [&](const ActiveVoice& v) { return v.name == name; }),
        voices_.end());
    SDL_UnlockAudioDevice(device_);
}

void SdlAudio::stop_all() {
    if (device_ == 0) {
        return;
    }
    SDL_LockAudioDevice(device_);
    voices_.clear();
    SDL_UnlockAudioDevice(device_);
    paused_ = false;
    SDL_PauseAudioDevice(device_, 0);
}

void SdlAudio::set_paused(bool paused) {
    paused_ = paused;
    if (device_ != 0) {
        SDL_PauseAudioDevice(device_, paused ? 1 : 0);
    }
}

void SdlAudio::audio_callback(void* userdata, Uint8* stream, int len) {
    static_cast<SdlAudio*>(userdata)->mix_audio(stream, len);
}

void SdlAudio::mix_audio(Uint8* stream, int len) {
    std::memset(stream, 0, static_cast<std::size_t>(len));
    if (voices_.empty() || len <= 0) {
        return;
    }
    const std::size_t ulen = static_cast<std::size_t>(len);
    std::size_t dst = 0;
    for (std::size_t i = 0; i < voices_.size(); ++i) {
        ActiveVoice v = voices_[i];
        if (!v.clip || v.clip->pcm.empty()) {
            continue;
        }
        if (v.loop) {
            std::size_t filled = 0;
            while (filled < ulen) {
                if (v.byte_pos >= v.clip->pcm.size()) {
                    v.byte_pos = 0;
                }
                const std::size_t rem = v.clip->pcm.size() - v.byte_pos;
                const std::size_t chunk = std::min(ulen - filled, rem);
                SDL_MixAudioFormat(stream + filled, v.clip->pcm.data() + v.byte_pos, spec_.format,
                                   static_cast<Uint32>(chunk), SDL_MIX_MAXVOLUME);
                v.byte_pos += chunk;
                filled += chunk;
            }
            if (v.byte_pos >= v.clip->pcm.size()) {
                v.byte_pos = 0;
            }
            voices_[dst++] = std::move(v);
            continue;
        }
        if (v.byte_pos >= v.clip->pcm.size()) {
            continue;
        }
        const std::size_t rem = v.clip->pcm.size() - v.byte_pos;
        const std::size_t chunk = std::min(ulen, rem);
        SDL_MixAudioFormat(stream, v.clip->pcm.data() + v.byte_pos, spec_.format,
                           static_cast<Uint32>(chunk), SDL_MIX_MAXVOLUME);
        v.byte_pos += chunk;
        if (v.byte_pos < v.clip->pcm.size()) {
            voices_[dst++] = std::move(v);
        }
    }
    voices_.resize(dst);
}

}  // namespace mappy
