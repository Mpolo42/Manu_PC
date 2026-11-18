// Simulador de ferramentas: uma copia deste exe chamada X.exe executa
// "%MOCK_DIR%\X.sh" no bash com os mesmos argumentos. Assim o script .bat e
// testado contra ferramentas falsas (docker, wsl, winget...), sem tocar nas
// verdadeiras.
using System;
using System.Diagnostics;
using System.IO;

static class Shim
{
    static int Main()
    {
        string exe = Process.GetCurrentProcess().MainModule.FileName;
        string name = Path.GetFileNameWithoutExtension(exe);
        string mockDir = Environment.GetEnvironmentVariable("MOCK_DIR");
        string bash = Environment.GetEnvironmentVariable("MOCK_BASH");
        if (string.IsNullOrEmpty(mockDir) || string.IsNullOrEmpty(bash))
        {
            Console.Error.WriteLine("shim(" + name + "): MOCK_DIR/MOCK_BASH nao definidos");
            return 97;
        }
        string script = Path.Combine(mockDir, name + ".sh");
        if (!File.Exists(script))
        {
            Console.Error.WriteLine("shim: ferramenta falsa inexistente: " + script);
            return 98;
        }
        var psi = new ProcessStartInfo(bash, "\"" + script + "\" " + StripArg0(Environment.CommandLine));
        psi.UseShellExecute = false;
        using (var p = Process.Start(psi))
        {
            p.WaitForExit();
            // O bash so devolve codigos ate 255; uma ferramenta falsa que precise
            // de um codigo maior (3010, reiniciar) grava em MOCK_STATE\exit_override.
            string state = Environment.GetEnvironmentVariable("MOCK_STATE");
            string ov = string.IsNullOrEmpty(state) ? null : Path.Combine(state, "exit_override");
            if (ov != null && File.Exists(ov))
            {
                string txt = File.ReadAllText(ov).Trim();
                File.Delete(ov);
                int code;
                if (int.TryParse(txt, out code)) return code;
            }
            return p.ExitCode;
        }
    }

    // Tira o nome do programa da linha de comando, mantendo os demais
    // argumentos exatamente como quem chamou os escreveu.
    static string StripArg0(string cmd)
    {
        int i = 0;
        if (cmd.Length > 0 && cmd[0] == '"')
        {
            i = cmd.IndexOf('"', 1);
            i = (i < 0) ? cmd.Length : i + 1;
        }
        else
        {
            while (i < cmd.Length && cmd[i] != ' ' && cmd[i] != '\t') i++;
        }
        return cmd.Substring(i).TrimStart();
    }
}
