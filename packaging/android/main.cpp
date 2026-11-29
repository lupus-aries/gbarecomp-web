// Ponto de entrada genérico do Android (qualquer cartucho, sem código por jogo).
// O game.toml empacotado fica em variants/game/game.toml nos arquivos privados do app.
#include <cstdlib>
#include <string>
#include <vector>

#include "mobile_platform.h"
#include "runtime.h"

static int game_main(int argc, char** argv) {
    // gravação de diagnóstico (replay de até 256 MiB) desligada por padrão, como na web
    setenv("GBARECOMP_DIAGNOSTICS", "0", 0);
    std::vector<std::string> args(argv, argv + argc);
    gbarecomp::MobileProcessOptions mobile;
    mobile.game_config = "variants/game/game.toml";
    mobile.program_name = "./game";
    const bool on_mobile = gbarecomp::mobile_prepare_process(args, mobile);

    // shortcut: o run_game desta versão do runtime não conhece --no-launcher (nem tem launcher
    // compilado aqui); tirar quando o engine for atualizado para a versão do EmeraldRecomp
    std::erase(args, std::string("--no-launcher"));

    gbarecomp::RunOptions opts;
    opts.launcher_game_config = "variants/game/game.toml";
    if (on_mobile) {
        opts.resume_suspend_state_on_launch = true;
        opts.ui_touch_friendly = true;  // gamepad virtual fica no padrão da plataforma (ligado)
        opts.orientation = gbarecomp::RunOptions::Orientation::Any;  // retrato ou paisagem, segue o aparelho
    }
    std::vector<char*> av;
    for (auto& s : args) av.push_back(s.data());
    return gbarecomp::run_game(static_cast<int>(av.size()), av.data(), opts);
}

#if defined(__ANDROID__)
extern "C" int SDL_main(int argc, char** argv) {
    return gbarecomp::mobile_run_with_stack(game_main, argc, argv);
}
#else
int main(int argc, char** argv) { return game_main(argc, argv); }
#endif
