// Derivada da ponte homologada no TFI-PERSIST-01.
// Compilada pelo .NET Framework existente; nenhuma DLL SQLite de terceiros.
using System;
using System.Collections;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;

[assembly: DefaultDllImportSearchPaths(DllImportSearchPath.System32)]

namespace Tfi.Persistence.Runtime
{
    internal static class Native
    {
        private const string Dll = "winsqlite3.dll";
        [DllImport(Dll, CallingConvention=CallingConvention.Cdecl, ExactSpelling=true)] internal static extern int sqlite3_libversion_number();
        [DllImport(Dll, CallingConvention=CallingConvention.Cdecl, ExactSpelling=true)] internal static extern int sqlite3_open_v2(byte[] path, out IntPtr db, int flags, IntPtr vfs);
        [DllImport(Dll, CallingConvention=CallingConvention.Cdecl, ExactSpelling=true)] internal static extern int sqlite3_close(IntPtr db);

        [DllImport(Dll, CallingConvention=CallingConvention.Cdecl, ExactSpelling=true)] internal static extern int sqlite3_prepare16_v2(IntPtr db, IntPtr sql, int bytes, out IntPtr stmt, out IntPtr tail);
        [DllImport(Dll, CallingConvention=CallingConvention.Cdecl, ExactSpelling=true)] internal static extern int sqlite3_step(IntPtr stmt);
        [DllImport(Dll, CallingConvention=CallingConvention.Cdecl, ExactSpelling=true)] internal static extern int sqlite3_finalize(IntPtr stmt);
        [DllImport(Dll, CallingConvention=CallingConvention.Cdecl, ExactSpelling=true)] internal static extern int sqlite3_get_autocommit(IntPtr db);
        [DllImport(Dll, CallingConvention=CallingConvention.Cdecl, ExactSpelling=true)] internal static extern int sqlite3_bind_parameter_count(IntPtr stmt);
        [DllImport(Dll, CallingConvention=CallingConvention.Cdecl, ExactSpelling=true)] internal static extern IntPtr sqlite3_bind_parameter_name(IntPtr stmt, int i);
        [DllImport(Dll, CallingConvention=CallingConvention.Cdecl, ExactSpelling=true)] internal static extern int sqlite3_bind_null(IntPtr stmt, int i);
        [DllImport(Dll, CallingConvention=CallingConvention.Cdecl, ExactSpelling=true)] internal static extern int sqlite3_bind_int64(IntPtr stmt, int i, long value);
        [DllImport(Dll, CallingConvention=CallingConvention.Cdecl, ExactSpelling=true)] internal static extern int sqlite3_bind_double(IntPtr stmt, int i, double value);
        [DllImport(Dll, CallingConvention=CallingConvention.Cdecl, ExactSpelling=true)] internal static extern int sqlite3_bind_text16(IntPtr stmt, int i, byte[] value, int bytes, IntPtr destructor);
        [DllImport(Dll, CallingConvention=CallingConvention.Cdecl, ExactSpelling=true)] internal static extern int sqlite3_column_count(IntPtr stmt);
        [DllImport(Dll, CallingConvention=CallingConvention.Cdecl, ExactSpelling=true)] internal static extern IntPtr sqlite3_column_name16(IntPtr stmt, int i);
        [DllImport(Dll, CallingConvention=CallingConvention.Cdecl, ExactSpelling=true)] internal static extern int sqlite3_column_type(IntPtr stmt, int i);
        [DllImport(Dll, CallingConvention=CallingConvention.Cdecl, ExactSpelling=true)] internal static extern long sqlite3_column_int64(IntPtr stmt, int i);
        [DllImport(Dll, CallingConvention=CallingConvention.Cdecl, ExactSpelling=true)] internal static extern double sqlite3_column_double(IntPtr stmt, int i);
        [DllImport(Dll, CallingConvention=CallingConvention.Cdecl, ExactSpelling=true)] internal static extern IntPtr sqlite3_column_text16(IntPtr stmt, int i);
        [DllImport(Dll, CallingConvention=CallingConvention.Cdecl, ExactSpelling=true)] internal static extern int sqlite3_column_bytes16(IntPtr stmt, int i);
    }

    // Porta focal: apenas SQL confiável do repositório e valores parametrizados.
    // Não é implementação geral ADO.NET; BLOBs e parâmetros posicionais não são suportados.
    public sealed class NativeConnection : IDisposable
    {
        private IntPtr db;
        private static readonly Encoding Utf8 = new UTF8Encoding(false, true);
        private static readonly Encoding Utf16 = new UnicodeEncoding(false, false, true);
        public static int VersionNumber() { return Native.sqlite3_libversion_number(); }

        public NativeConnection(string path, bool create, bool readOnly)
        {
            if (String.IsNullOrEmpty(path) || path.IndexOf('\0') >= 0)
                throw new ArgumentException("Caminho SQLite inválido.");
            int rc = Native.sqlite3_open_v2(Utf8.GetBytes(path + "\0"), out db,
                (readOnly ? 1 : 2) | (create ? 4 : 0) | 0x10000, IntPtr.Zero);
            if (rc != 0)
            {
                Exception failure = Error(rc);
                if (db != IntPtr.Zero) { Native.sqlite3_close(db); db = IntPtr.Zero; }
                throw failure;
            }
        }

        private Exception Error(int rc)
        {
            return new InvalidOperationException("TFI_SQLITE_" + rc.ToString(System.Globalization.CultureInfo.InvariantCulture));
        }
        private void RequireOpen()
        {
            if (db == IntPtr.Zero) throw new ObjectDisposedException("NativeConnection");
        }
        private void Ok(int rc) { if (rc != 0) throw Error(rc); }
        internal bool InTransaction
        {
            get { RequireOpen(); return Native.sqlite3_get_autocommit(db) == 0; }
        }

        private void Bind(IntPtr stmt, IDictionary values)
        {
            int count = Native.sqlite3_bind_parameter_count(stmt);
            for (int i=1; i<=count; i++)
            {
                string name = Marshal.PtrToStringAnsi(Native.sqlite3_bind_parameter_name(stmt, i));
                if (String.IsNullOrEmpty(name) || name[0] != '@' || !values.Contains(name.Substring(1)))
                    throw new ArgumentException("Parâmetro SQL ausente ou não suportado: " + name);
                object value = values[name.Substring(1)];
                while (value is System.Management.Automation.PSObject)
                    value = ((System.Management.Automation.PSObject)value).BaseObject;
                int rc;
                if (value == null || value == DBNull.Value) rc = Native.sqlite3_bind_null(stmt, i);
                else if (value is string)
                {
                    string text = (string)value;
                    byte[] bytes = Utf16.GetBytes(text + "\0");
                    rc = Native.sqlite3_bind_text16(stmt, i, bytes, bytes.Length - 2, new IntPtr(-1));
                }
                else if (value is long || value is int || value is short || value is byte ||
                         value is sbyte || value is ushort || value is uint || value is bool)
                    rc = Native.sqlite3_bind_int64(stmt, i, Convert.ToInt64(value));
                else if (value is double || value is float)
                    rc = Native.sqlite3_bind_double(stmt, i, Convert.ToDouble(value));
                else throw new ArgumentException("Tipo de parâmetro não suportado: " + value.GetType().FullName);
                Ok(rc);
            }
        }

        private object Column(IntPtr stmt, int i)
        {
            switch (Native.sqlite3_column_type(stmt, i))
            {
                case 1: return Native.sqlite3_column_int64(stmt, i);
                case 2: return Native.sqlite3_column_double(stmt, i);
                case 3:
                    IntPtr p = Native.sqlite3_column_text16(stmt, i);
                    int n = Native.sqlite3_column_bytes16(stmt, i);
                    if (p == IntPtr.Zero || n < 0 || (n & 1) != 0)
                        throw new InvalidOperationException("Texto SQLite inválido.");
                    return Marshal.PtrToStringUni(p, n / 2);
                case 5: return null;
                default: throw new InvalidOperationException("Tipo de coluna não suportado.");
            }
        }

        public object Execute(string sql, IDictionary values, string mode, NativeTransaction tx)
        {
            RequireOpen();
            if (tx != null) tx.AssertOwner(this);
            if (String.IsNullOrEmpty(sql) || sql.IndexOf('\0') >= 0 || values == null ||
                (mode != "Exec" && mode != "Scalar" && mode != "Row" && mode != "Rows"))
                throw new ArgumentException("Comando focal inválido.");
            Utf16.GetByteCount(sql);
            IntPtr buffer = Marshal.StringToHGlobalUni(sql);
            object result = null;
            var resultRows = new List<Hashtable>();
            int statements = 0;
            try
            {
                int total = checked(sql.Length * 2);
                int offset = 0;
                while (offset < total)
                {
                    IntPtr current = IntPtr.Add(buffer, offset);
                    IntPtr stmt = IntPtr.Zero;
                    IntPtr tail;
                    int rc = Native.sqlite3_prepare16_v2(db, current, total - offset, out stmt, out tail);
                    bool completed = false;
                    try
                    {
                        Ok(rc);
                        long next = tail.ToInt64() - buffer.ToInt64();
                        if (next <= offset || next > total || (next & 1) != 0)
                            throw new InvalidOperationException("Fronteira SQL inválida.");
                        offset = (int)next;
                        if (stmt == IntPtr.Zero) { completed = true; continue; }
                        statements++;
                        if (statements > 1 && (mode != "Exec" || values.Count != 0))
                            throw new InvalidOperationException("Múltiplas instruções somente em Exec sem parâmetros.");
                        Bind(stmt, values);
                        int rows = 0;
                        while ((rc = Native.sqlite3_step(stmt)) == 100)
                        {
                            rows++;
                            if (mode == "Scalar" && rows == 1) result = Column(stmt, 0);
                            if (mode == "Row" || mode == "Rows")
                            {
                                if (mode == "Row" && rows != 1) throw new InvalidOperationException("Consulta focal retornou mais de uma linha.");
                                Hashtable row = new Hashtable(StringComparer.OrdinalIgnoreCase);
                                for (int i=0; i<Native.sqlite3_column_count(stmt); i++)
                                    row.Add(Marshal.PtrToStringUni(Native.sqlite3_column_name16(stmt, i)), Column(stmt, i));
                                if (mode == "Rows") resultRows.Add(row);
                                else result = row;
                            }
                        }
                        if (rc != 101) throw Error(rc);
                        completed = true;
                    }
                    finally
                    {
                        if (stmt != IntPtr.Zero)
                        {
                            int final = Native.sqlite3_finalize(stmt);
                            if (completed) Ok(final);
                        }
                    }
                }
                if (statements == 0) throw new ArgumentException("Nenhuma instrução SQL.");
                return mode == "Rows" ? resultRows.ToArray() : result;
            }
            finally { Marshal.FreeHGlobal(buffer); }
        }

        internal void Control(string sql) { Execute(sql, new Hashtable(), "Exec", null); }

        public NativeTransaction BeginTransaction(bool write)
        {
            if (InTransaction) throw new InvalidOperationException("Transação já aberta.");
            Control(write ? "BEGIN IMMEDIATE" : "BEGIN");
            return new NativeTransaction(this);
        }

        public void Dispose()
        {
            if (db == IntPtr.Zero) return;
            // sqlite3_close reverte transação aberta e falha se restarem statements.
            Ok(Native.sqlite3_close(db));
            db = IntPtr.Zero;
        }
    }

    public sealed class NativeTransaction : IDisposable
    {
        private NativeConnection owner;
        internal NativeTransaction(NativeConnection c) { owner = c; }
        internal void AssertOwner(NativeConnection c)
        {
            if (owner != c || !c.InTransaction) throw new InvalidOperationException("Transação inválida.");
        }
        public void Commit()
        {
            if (owner == null) throw new InvalidOperationException("Transação encerrada.");
            AssertOwner(owner);
            owner.Control("COMMIT");
            owner = null;
        }
        public void Rollback()
        {
            if (owner == null) throw new InvalidOperationException("Transação encerrada.");
            if (owner.InTransaction) owner.Control("ROLLBACK");
            owner = null;
        }
        public void Dispose() { if (owner != null) Rollback(); }
    }
}
