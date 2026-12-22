// GUI launcher for the self-contained Windows distribution.
package main

import (
	"archive/zip"
	"bytes"
	_ "embed"
	"fmt"
	"io"
	"os"
	"os/exec"
	"path/filepath"
	"syscall"
	"unsafe"
)

//go:embed warehouse.bin
var payload []byte

func extract(dir string) error {
	contents, err := zip.NewReader(bytes.NewReader(payload), int64(len(payload)))
	if err != nil {
		return err
	}
	for _, item := range contents.File {
		name, err := filepath.Localize(item.Name)
		if err != nil || !filepath.IsLocal(name) || !item.Mode().IsRegular() {
			return fmt.Errorf("Invalid application file: %q", item.Name)
		}
		target := filepath.Join(dir, name)
		if err := os.MkdirAll(filepath.Dir(target), 0700); err != nil {
			return err
		}
		src, err := item.Open()
		if err != nil {
			return err
		}
		out, err := os.OpenFile(target, os.O_CREATE|os.O_EXCL|os.O_WRONLY, 0600)
		if err != nil {
			src.Close()
			return err
		}
		_, copyErr := io.Copy(out, src)
		src.Close()
		closeErr := out.Close()
		if copyErr != nil {
			return copyErr
		}
		if closeErr != nil {
			return closeErr
		}
	}
	return nil
}

func run() error {
	data, err := os.UserCacheDir()
	if err != nil {
		return err
	}
	home := filepath.Join(data, "Oyudent", "Warehouse")
	if err := os.MkdirAll(home, 0700); err != nil {
		return err
	}
	dir, err := os.MkdirTemp(home, "run-")
	if err != nil {
		return err
	}
	defer os.RemoveAll(dir)
	if err := extract(dir); err != nil {
		return err
	}
	tools := filepath.Join(dir, "tools")
	cmd := exec.Command(filepath.Join(tools, "pythonw.exe"), "-I", "-B", filepath.Join(tools, "desktop.py"), home)
	cmd.Dir = tools
	return cmd.Run()
}

func main() {
	if err := run(); err != nil {
		title, _ := syscall.UTF16PtrFromString("Oyudent Warehouse")
		msg, _ := syscall.UTF16PtrFromString("Warehouse could not start.\r\n" + err.Error())
		syscall.NewLazyDLL("user32.dll").NewProc("MessageBoxW").Call(
			0, uintptr(unsafe.Pointer(msg)), uintptr(unsafe.Pointer(title)), 0x10)
		os.Exit(1)
	}
}
