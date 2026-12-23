"use client";
import { useCallback, useState } from "react";
import type { ErrorCode } from "@/lib/auth/action";
import { checkFile, type Folder, type MediaItem, type MediaKind } from "@/lib/media";
import { createUpload, finalizeUpload } from "@/services/admin/media";

export type UploadState = { key: string; name: string; progress: number; error?: ErrorCode };

function put(url: string, file: File, onProgress: (percent: number) => void) {
  return new Promise<void>((resolve, reject) => {
    // XMLHttpRequest because fetch cannot report upload progress.
    const request = new XMLHttpRequest();
    request.upload.onprogress = (e) => e.lengthComputable && onProgress(Math.round((e.loaded / e.total) * 100));
    request.onload = () => (request.status < 300 ? resolve() : reject(new Error(String(request.status))));
    request.onerror = () => reject(new Error("network"));
    request.open("PUT", url);
    request.setRequestHeader("Content-Type", file.type);
    request.setRequestHeader("Cache-Control", "max-age=31536000");
    request.send(file);
  });
}

async function dimensions(file: File) {
  try {
    const bitmap = await createImageBitmap(file);
    const size = { width: bitmap.width, height: bitmap.height };
    bitmap.close();
    return size;
  } catch {
    return { width: null, height: null };
  }
}

export function useUpload(folder: Folder, onUploaded: (item: MediaItem) => void, kind?: MediaKind) {
  const [uploads, setUploads] = useState<UploadState[]>([]);

  const upload = useCallback(
    async (files: Iterable<File>) => {
      for (const file of files) {
        const key = `${file.name}-${crypto.randomUUID()}`;
        const patch = (p: Partial<UploadState>) => setUploads((all) => all.map((u) => (u.key === key ? { ...u, ...p } : u)));
        const problem = checkFile(file, kind);
        setUploads((all) => [...all, { key, name: file.name, progress: 0, error: problem ?? undefined }]);
        if (problem) continue;
        try {
          const ticket = await createUpload({ type: file.type, size: file.size, folder });
          if (!ticket.ok) {
            patch({ error: ticket.error });
            continue;
          }
          await put(ticket.data.url, file, (progress) => patch({ progress }));
          const saved = await finalizeUpload({ bucket: ticket.data.bucket, path: ticket.data.path, name: file.name, folder, ...(await dimensions(file)) });
          if (!saved.ok) {
            patch({ error: saved.error });
            continue;
          }
          setUploads((all) => all.filter((u) => u.key !== key));
          onUploaded(saved.data);
        } catch {
          patch({ error: "upload" });
        }
      }
    },
    [folder, kind, onUploaded],
  );
  const dismiss = (key: string) => setUploads((all) => all.filter((u) => u.key !== key));
  return { uploads, upload, dismiss };
}
