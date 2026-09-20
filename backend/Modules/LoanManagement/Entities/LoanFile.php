<?php

namespace Modules\LoanManagement\Entities;

use Illuminate\Database\Eloquent\Model;

class LoanFile extends Model
{
    protected $connection = 'mysql_loan';
    protected $table = 'loan_files';

    protected $guarded = [];
}

