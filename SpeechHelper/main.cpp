#include <algorithm>
#include <cstdint>
#include <cstdio>
#include <memory>
#include <string>
#include <vector>

#include "llama.h"
#include "mtmd-helper.h"
#include "mtmd.h"

namespace {

enum Request : uint32_t { kWords = 1, kAudio = 2 };
enum Reply : uint32_t { kReady = 0, kText = 1, kFailed = 2 };

constexpr uint32_t kLongestPayload = 64u << 20;
constexpr int kContext = 2048;
constexpr int kBatch = 1024;
constexpr int kSampleRate = 16000;
constexpr int kFewestTokens = 32;
constexpr int kTokensPerSecond = 12;

template <auto Free> struct Freed {
    template <class T> void operator()(T * held) const { Free(held); }
};
using Model = std::unique_ptr<llama_model, Freed<llama_model_free>>;
using Context = std::unique_ptr<llama_context, Freed<llama_free>>;
using Audio = std::unique_ptr<mtmd_context, Freed<mtmd_free>>;
using Clip = std::unique_ptr<mtmd_bitmap, Freed<mtmd_bitmap_free>>;
using Chunks = std::unique_ptr<mtmd_input_chunks, Freed<mtmd_input_chunks_free>>;

bool read_all(void * into, size_t size) { return size == 0 || fread(into, 1, size, stdin) == size; }

void reply(Reply kind, const std::string & text) {
    const uint32_t head[2] = { kind, static_cast<uint32_t>(text.size()) };
    fwrite(head, sizeof(head), 1, stdout);
    fwrite(text.data(), 1, text.size(), stdout);
    fflush(stdout);
}

class Recognizer {
  public:
    bool load(const char * model_path, const char * audio_path) {
        auto model_params = llama_model_default_params();
        model_params.n_gpu_layers = 999;
        model.reset(llama_model_load_from_file(model_path, model_params));
        if (!model) return false;
        auto context_params = llama_context_default_params();
        context_params.n_ctx = kContext;
        context_params.n_batch = kBatch;
        context_params.n_ubatch = kBatch;
        context.reset(llama_init_from_model(model.get(), context_params));
        auto audio_params = mtmd_context_params_default();
        audio_params.print_timings = false;
        audio.reset(mtmd_init_from_file(audio_path, model.get(), audio_params));
        return context && audio && mtmd_support_audio(audio.get()) && mtmd_get_audio_sample_rate(audio.get()) == kSampleRate;
    }

    bool recognize(const std::vector<float> & samples, const std::string & words, std::string & text) {
        llama_memory_clear(llama_get_memory(context.get()), true);
        Clip clip(mtmd_bitmap_init_from_audio(samples.size(), samples.data()));
        Chunks chunks(mtmd_input_chunks_init());
        if (!clip || !tokenize(clip.get(), words, chunks.get())) return false;
        if (mtmd_helper_get_n_tokens(chunks.get()) >= kContext) return false;
        llama_pos position = 0;
        if (mtmd_helper_eval_chunks(audio.get(), context.get(), chunks.get(), 0, 0, kBatch, true, &position) != 0) return false;
        return answer(position, most_tokens(samples.size()), text);
    }

  private:
    Model model;
    Context context;
    Audio audio;

    static int most_tokens(size_t samples) { return kFewestTokens + static_cast<int>(samples / kSampleRate) * kTokensPerSecond; }

    bool tokenize(const mtmd_bitmap * clip, const std::string & words, mtmd_input_chunks * chunks) const {
        const std::string before = "<|im_start|>system\n";
        const std::string between = "<|im_end|>\n<|im_start|>user\n";
        const std::string after = "<|im_end|>\n<|im_start|>assistant\n";
        const mtmd_input_text head { before.data(), before.size(), false, true };
        const mtmd_input_text list { words.data(), words.size(), false, false };
        const mtmd_input_text middle { between.data(), between.size(), false, true };
        const mtmd_input_text tail { after.data(), after.size(), false, true };
        const mtmd_input_part head_part { &head, nullptr }, list_part { &list, nullptr }, middle_part { &middle, nullptr };
        const mtmd_input_part clip_part { nullptr, clip }, tail_part { &tail, nullptr };
        std::vector<const mtmd_input_part *> parts { &head_part };
        if (!words.empty()) parts.push_back(&list_part);
        parts.insert(parts.end(), { &middle_part, &clip_part, &tail_part });
        return mtmd_tokenize_from_parts(audio.get(), chunks, parts.data(), parts.size(), false) == 0;
    }

    bool answer(llama_pos position, int most, std::string & text) {
        const llama_vocab * vocab = llama_model_get_vocab(model.get());
        const int count = llama_vocab_n_tokens(vocab);
        for (int made = 0; made < most && position < kContext; ++made, ++position) {
            const float * scores = llama_get_logits_ith(context.get(), -1);
            if (!scores) return false;
            llama_token token = static_cast<llama_token>(std::max_element(scores, scores + count) - scores);
            if (llama_vocab_is_eog(vocab, token)) return true;
            text += piece(vocab, token);
            if (llama_decode(context.get(), llama_batch_get_one(&token, 1)) != 0) return false;
        }
        return true;
    }

    static std::string piece(const llama_vocab * vocab, llama_token token) {
        std::string text(64, '\0');
        int size = llama_token_to_piece(vocab, token, text.data(), static_cast<int>(text.size()), 0, true);
        if (size < 0) {
            text.resize(-size);
            size = llama_token_to_piece(vocab, token, text.data(), static_cast<int>(text.size()), 0, true);
        }
        text.resize(std::max(size, 0));
        return text;
    }
};

void quiet(ggml_log_level level, const char * text, void *) {
    if (level == GGML_LOG_LEVEL_ERROR) fputs(text, stderr);
}

}

int main(int count, char ** arguments) {
    if (count != 3) return 2;
    llama_log_set(quiet, nullptr);
    mtmd_log_set(quiet, nullptr);
    mtmd_helper_log_set(quiet, nullptr);
    llama_backend_init();
    Recognizer recognizer;
    if (!recognizer.load(arguments[1], arguments[2])) {
        reply(kFailed, "load");
        return 1;
    }
    std::string ignored;
    recognizer.recognize(std::vector<float>(kSampleRate, 0.0f), "", ignored);
    reply(kReady, "");
    std::string words;
    uint32_t head[2];
    while (read_all(head, sizeof(head))) {
        if (head[1] > kLongestPayload) return 1;
        if (head[0] == kWords) {
            words.resize(head[1]);
            if (!read_all(words.data(), words.size())) return 0;
        } else if (head[0] == kAudio && head[1] % sizeof(float) == 0) {
            std::vector<float> samples(head[1] / sizeof(float));
            if (!read_all(samples.data(), head[1])) return 0;
            std::string text;
            const bool heard = !samples.empty() && recognizer.recognize(samples, words, text);
            reply(heard ? kText : kFailed, text);
        } else {
            return 1;
        }
    }
    return 0;
}
