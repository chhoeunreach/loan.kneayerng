<?php

namespace Modules\LoanManagement\Http\Requests;

use Illuminate\Foundation\Http\FormRequest;
use Illuminate\Validation\Rule;

class StoreChatMessageRequest extends FormRequest
{
    public function authorize(): bool
    {
        return true;
    }

    public function rules(): array
    {
        $types = ['text', 'image', 'file', 'audio', 'location'];

        return [
            'message_type' => ['required', 'string', Rule::in($types)],
            'message' => ['nullable', 'string'],
            'file' => ['nullable', 'file'],
            'audio_duration_seconds' => ['nullable', 'numeric'],
            'latitude' => ['nullable', 'numeric'],
            'longitude' => ['nullable', 'numeric'],
            'location_address' => ['nullable', 'string', 'max:255'],
        ];
    }

    public function withValidator($validator): void
    {
        $validator->after(function ($validator) {
            $type = (string)$this->input('message_type');

            if ($type === 'text' && trim((string)$this->input('message')) === '') {
                $validator->errors()->add('message', 'Message is required.');
            }

            if (in_array($type, ['image', 'file', 'audio'], true) && !$this->hasFile('file')) {
                $validator->errors()->add('file', 'File is required.');
            }

            if ($type === 'location') {
                if ($this->input('latitude') === null || $this->input('longitude') === null) {
                    $validator->errors()->add('latitude', 'Latitude and longitude are required.');
                }
            }
        });
    }
}

