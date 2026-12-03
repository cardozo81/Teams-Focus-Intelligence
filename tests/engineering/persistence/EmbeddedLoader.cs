// TFI-PERSIST-01: carregador de prova, sem busca em diretórios de usuário.
namespace Tfi.Persistence.Proof
{
    public static class EmbeddedLoader
    {
        [System.Runtime.InteropServices.DllImport("kernel32.dll", CharSet=System.Runtime.InteropServices.CharSet.Unicode, ExactSpelling=true, SetLastError=true)]
        private static extern System.IntPtr LoadLibraryExW(string path, System.IntPtr file, uint flags);

        private static System.IntPtr handle;
        public static void Load(string path)
        {
            if (handle != System.IntPtr.Zero || !System.IO.Path.IsPathRooted(path))
                throw new System.InvalidOperationException("Carregamento embarcado inválido.");
            // LOAD_LIBRARY_SEARCH_SYSTEM32 para dependências. Caminho do DLL é absoluto.
            handle = LoadLibraryExW(path, System.IntPtr.Zero, 0x00000800);
            if (handle == System.IntPtr.Zero)
                throw new System.ComponentModel.Win32Exception(System.Runtime.InteropServices.Marshal.GetLastWin32Error());
            // Referência mantida pelo processo de prova; não descarregar durante uma sessão.
        }
    }
}
