<?php

namespace Modules\LoanManagement\Http\Requests;

use Illuminate\Foundation\Http\FormRequest;
use Illuminate\Validation\Rule;

class StoreChatThreadRequest extends FormRequest
{
    public function authorize(): bool
    {
        return true;
    }

    public function rules(): array
    {
        return [
            'business_id' => ['nullable', 'integer'],
            'location_id' => ['nullable', 'integer'],
            'customer_id' => ['nullable', 'integer'],
            'loan_id' => ['nullable', 'integer'],
            'staff_id' => ['nullable', 'integer'],
            'subject' => ['nullable', 'string', 'max:255'],
            'type' => ['required', 'string', Rule::in([
                'customer_staff',
                'customer_collector',
                'customer_admin',
                'staff_admin',
            ])],
            'priority' => ['nullable', 'string', Rule::in(['low', 'normal', 'high', 'urgent'])],
        ];
    }
}

