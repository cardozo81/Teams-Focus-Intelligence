// Carregador derivado do TFI-PERSIST-01, sem busca em diretórios de usuário.
namespace Tfi.Persistence.Runtime
{
    public static class EmbeddedLoader
    {
        [System.Runtime.InteropServices.DllImport("kernel32.dll", CharSet=System.Runtime.InteropServices.CharSet.Unicode, ExactSpelling=true, SetLastError=true)]
        private static extern System.IntPtr LoadLibraryExW(string path, System.IntPtr file, uint flags);

        [System.Runtime.InteropServices.StructLayout(System.Runtime.InteropServices.LayoutKind.Sequential)]
        private struct FileInformation
        {
            internal uint attributes, creationLow, creationHigh, accessLow, accessHigh, writeLow, writeHigh;
            internal uint volume, sizeHigh, sizeLow, links, indexHigh, indexLow;
        }

        [System.Runtime.InteropServices.DllImport("kernel32.dll", ExactSpelling=true, SetLastError=true)]
        [return: System.Runtime.InteropServices.MarshalAs(System.Runtime.InteropServices.UnmanagedType.Bool)]
        private static extern bool GetFileInformationByHandle(Microsoft.Win32.SafeHandles.SafeFileHandle handle,
            out FileInformation info);

        public static void AssertSingleLink(string path)
        {
            using (var file = System.IO.File.Open(path, System.IO.FileMode.Open, System.IO.FileAccess.Read,
                System.IO.FileShare.ReadWrite | System.IO.FileShare.Delete))
            {
                FileInformation info;
                if (!GetFileInformationByHandle(file.SafeFileHandle, out info) || info.links != 1)
                    throw new System.InvalidOperationException("TFI_DB_LINK");
            }
        }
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
