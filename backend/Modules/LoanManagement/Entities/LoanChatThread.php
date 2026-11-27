<?php

namespace Modules\LoanManagement\Entities;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\SoftDeletes;
use Illuminate\Database\Eloquent\Relations\HasMany;

class LoanChatThread extends Model
{
    use SoftDeletes;

    protected $connection = 'mysql_loan';
    protected $table = 'loan_chat_threads';

    protected $fillable = [
        'thread_number',
        'business_id',
        'location_id',
        'customer_id',
        'staff_id',
        'loan_id',
        'subject',
        'type',
        'status',
        'priority',
        'last_message',
        'last_message_type',
        'last_message_at',
        'unread_customer_count',
        'unread_staff_count',
        'closed_at',
        'closed_by',
        'created_by_type',
        'created_by_id',
    ];

    protected $casts = [
        'last_message_at' => 'datetime',
        'closed_at' => 'datetime',
    ];

    public function messages(): HasMany
    {
        return $this->hasMany(LoanChatMessage::class, 'thread_id');
    }

    public function participants(): HasMany
    {
        return $this->hasMany(LoanChatParticipant::class, 'thread_id');
    }
}

