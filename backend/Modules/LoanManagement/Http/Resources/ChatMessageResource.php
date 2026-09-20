<?php

namespace Modules\LoanManagement\Http\Resources;

use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

class ChatMessageResource extends JsonResource
{
    public function toArray(Request $request): array
    {
        $file = null;
        if (!empty($this->file_url) || !empty($this->file_id)) {
            $file = [
                'id' => (int)($this->file_id ?? 0),
                'url' => (string)($this->file_url ?? ''),
                'name' => (string)($this->file_name ?? ''),
                'mime' => (string)($this->file_mime ?? ''),
                'size' => (int)($this->file_size ?? 0),
            ];
        }

        $location = null;
        if (!empty($this->latitude) && !empty($this->longitude)) {
            $location = [
                'latitude' => (double)$this->latitude,
                'longitude' => (double)$this->longitude,
                'address' => (string)($this->location_address ?? ''),
            ];
        }

        return [
            'id' => (int)$this->id,
            'thread_id' => (int)$this->thread_id,
            'sender_type' => (string)($this->sender_type ?? ''),
            'sender_id' => (int)($this->sender_id ?? 0),
            'sender_name' => (string)($this->sender_name_snapshot ?? ''),
            'message' => (string)($this->message ?? ''),
            'message_type' => (string)($this->message_type ?? 'text'),
            'file' => $file,
            'location' => $location,
            'audio_duration_seconds' => $this->audio_duration_seconds === null ? null : (int)$this->audio_duration_seconds,
            'created_at' => (string)optional($this->created_at)->format('Y-m-d H:i:s'),
        ];
    }
}

