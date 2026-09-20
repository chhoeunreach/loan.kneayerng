<?php

namespace Modules\LoanManagement\Http\Resources;

use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

class ChatFileResource extends JsonResource
{
    public function toArray(Request $request): array
    {
        if ($this->resource === null) return [];

        return [
            'id' => (int)($this['id'] ?? 0),
            'url' => (string)($this['url'] ?? ''),
            'name' => (string)($this['name'] ?? ''),
            'mime' => (string)($this['mime'] ?? ''),
            'size' => (int)($this['size'] ?? 0),
        ];
    }
}

