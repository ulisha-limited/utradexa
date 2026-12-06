# Checks firebase/firestore.rules against the LOCAL Firestore emulator
# (no production data is touched). The emulator accepts unsigned tokens, so
# we can simulate the super-admin's verified-email sign-in.
$ErrorActionPreference = 'Stop'
$base = 'http://127.0.0.1:8085/v1/projects/utradexa/databases/(default)/documents'
$fails = 0
$out = [System.Collections.Generic.List[string]]::new()

function B64Url([string]$s) {
  [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($s)).TrimEnd('=').Replace('+', '-').Replace('/', '_')
}
function Token($uid, $email, [bool]$verified = $true) {
  $now = [int][double]::Parse((Get-Date -UFormat %s))
  $payload = @{ sub = $uid; user_id = $uid; email = $email; email_verified = $verified; iat = $now; exp = $now + 3600; aud = 'utradexa'; iss = 'https://securetoken.google.com/utradexa'; auth_time = $now; firebase = @{ sign_in_provider = 'password' } } | ConvertTo-Json -Compress
  (B64Url '{"alg":"none","typ":"JWT"}') + '.' + (B64Url $payload) + '.'
}
function V($v) {
  if ($null -eq $v) { return @{ nullValue = $null } }
  if ($v -is [bool]) { return @{ booleanValue = $v } }
  if ($v -is [int]) { return @{ integerValue = "$v" } }
  if ($v -is [datetime]) { return @{ timestampValue = $v.ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ') } }
  if ($v -is [System.Collections.IDictionary]) { return @{ mapValue = @{ fields = (F $v) } } }
  if ($v -is [array]) { return @{ arrayValue = @{ values = @($v | ForEach-Object { V $_ }) } } }
  return @{ stringValue = "$v" }
}
function F($map) { $o = @{}; foreach ($k in $map.Keys) { $o[$k] = V $map[$k] }; $o }
function Call($method, $url, $token, $body) {
  $h = @{}; if ($token) { $h['Authorization'] = "Bearer $token" }
  try {
    $a = @{ Method = $method; Uri = $url; Headers = $h; ContentType = 'application/json'; UseBasicParsing = $true }
    if ($body) { $a['Body'] = ($body | ConvertTo-Json -Depth 30) }
    return [int](Invoke-WebRequest @a).StatusCode
  } catch { if ($_.Exception.Response) { return [int]$_.Exception.Response.StatusCode }; throw }
}
# PATCH with an update mask = Firestore "update" of only these fields.
function Patch($path, $token, $fields, [switch]$merge) {
  $url = "$base/$path"
  if ($merge) { $url += '?' + (($fields.Keys | ForEach-Object { "updateMask.fieldPaths=$_" }) -join '&') }
  Call 'PATCH' $url $token @{ fields = (F $fields) }
}
function Get-Doc($path, $token) { Call 'GET' "$base/$path" $token $null }
function Expect($name, $want, $got) {
  $ok = ($want -eq 'allow' -and $got -eq 200) -or ($want -eq 'deny' -and $got -eq 403)
  if (-not $ok) { $script:fails++ }
  $script:out.Add(('{0}  {1,-5} got {2}  {3}' -f ($(if ($ok) { 'PASS' } else { 'FAIL' })), $want, $got, $name))
}

$super    = Token 'super' 'paulelite606@gmail.com'
$superUnv = Token 'super2' 'paulelite606@gmail.com' $false
$memberA  = Token 'memberA' 'a@test.com'
$memberB  = Token 'memberB' 'b@test.com'
$supplier = Token 'supp' 'supp@test.com'
$adminX   = Token 'adminX' 'x@test.com'
$now = Get-Date
$profile = { param($role) @{ role = $role; full_name = 'Test Member'; email = 't@test.com'; country = 'Nigeria'; company_name = $null; phone = $null; created_at = $now; updated_at = $now } }

# --- Profiles: members can't grant themselves a plan or status
$withPlan = & $profile 'buyer'; $withPlan['plan_id'] = 'premium'
Expect 'member cannot self-assign a plan on create' 'deny'  (Patch 'users/memberA' $memberA $withPlan)
Expect 'member creates own profile'                 'allow' (Patch 'users/memberA' $memberA (& $profile 'buyer'))
Expect 'member B creates own profile'               'allow' (Patch 'users/memberB' $memberB (& $profile 'buyer'))
Expect 'supplier creates own profile'               'allow' (Patch 'users/supp' $supplier (& $profile 'supplier'))
Expect 'admin X creates own profile'                'allow' (Patch 'users/adminX' $adminX (& $profile 'buyer'))
Expect 'member cannot upgrade own plan'             'deny'  (Patch 'users/memberA' $memberA @{ plan_id = 'premium' } -merge)
Expect 'member cannot unsuspend/suspend self'       'deny'  (Patch 'users/memberA' $memberA @{ status = 'active' } -merge)
Expect 'member cannot read another profile'         'deny'  (Get-Doc 'users/memberB' $memberA)
Expect 'super-admin reads any profile'              'allow' (Get-Doc 'users/memberB' $super)
Expect 'unverified super-admin email is refused'    'deny'  (Get-Doc 'users/memberB' $superUnv)

# --- Admins
Expect 'member cannot make self admin'              'deny'  (Patch 'admins/memberA' $memberA @{ email = 'a@test.com'; name = 'A'; granted_at = $now })
Expect 'super-admin grants admin X'                 'allow' (Patch 'admins/adminX' $super @{ email = 'x@test.com'; name = 'X'; granted_at = $now })
Expect 'admin X reads profiles'                     'allow' (Get-Doc 'users/memberA' $adminX)
Expect 'admin X cannot grant other admins'          'deny'  (Patch 'admins/memberB' $adminX @{ email = 'b@test.com'; name = 'B'; granted_at = $now })
Expect 'admin X assigns a plan'                     'allow' (Patch 'users/memberB' $adminX @{ plan_id = 'pro' } -merge)
Expect 'admin X cannot edit member details'         'deny'  (Patch 'users/memberB' $adminX @{ full_name = 'Renamed' } -merge)

# --- Plans
$plan = @{ name = 'Pro'; price_label = 'USD 49 / month'; description = ''; features = @('a'); max_products = 50; max_quotes_per_month = 100; priority_listing = $true; featured_badge = $false; sort_order = 1; is_active = $true }
Expect 'member cannot write plans'                  'deny'  (Patch 'plans/pro' $memberA $plan)
Expect 'admin writes plans'                         'allow' (Patch 'plans/pro' $adminX $plan)
Expect 'guests can read plans'                      'allow' (Get-Doc 'plans/pro' $null)

# --- Plan requests
$req = { param($planId, $status) @{ member_name = 'A'; email = 'a@test.com'; current_plan_id = 'free'; requested_plan_id = $planId; status = $status; note = $null; created_at = $now } }
Expect 'member requests an existing plan'           'allow' (Patch 'plan_requests/memberA' $memberA (& $req 'pro' 'pending'))
Expect 'member cannot request a missing plan'       'deny'  (Patch 'plan_requests/memberA' $memberA (& $req 'ghost' 'pending'))
Expect 'member cannot approve own request'          'deny'  (Patch 'plan_requests/memberA' $memberA @{ status = 'approved' } -merge)
Expect 'admin approves the request'                 'allow' (Patch 'plan_requests/memberA' $adminX @{ status = 'approved'; resolved_at = $now } -merge)

# --- Suspension
Expect 'admin suspends member B'                    'allow' (Patch 'users/memberB' $adminX @{ status = 'suspended' } -merge)
$rfq = { param($owner) @{ product_name = 'Sesame'; quantity = '1 MT'; destination = 'India'; buyer_location = 'Ghana'; details = $null; category_id = $null; buyer_id = $owner; buyer_name = 'X'; status = 'open'; is_sample = $false; posted_at = $now } }
Expect 'suspended member cannot reinstate self'     'deny'  (Patch 'users/memberB' $memberB @{ status = 'active' } -merge)
Expect 'suspended member cannot post a request'     'deny'  (Patch 'rfqs/r-b' $memberB (& $rfq 'memberB'))
Expect 'active member posts a request'              'allow' (Patch 'rfqs/r-a' $memberA (& $rfq 'memberA'))

$commit = 'http://127.0.0.1:8085/v1/projects/utradexa/databases/(default)/documents:commit'
$utc = (Get-Date).ToUniversalTime()
$monthKey = $utc.Year * 12 + $utc.Month - 1

# --- Suppliers and verification
$company = @{ name = 'Supp Ltd'; country = 'Nigeria'; owner_id = 'supp'; city = $null; business_type = 'Exporter'; description = $null; website = $null; category_ids = @(); verification_status = 'unverified'; logo_url = $null; year_established = $null; created_at = $now; updated_at = $now }
Expect 'supplier creates an unverified company'     'allow' (Patch 'suppliers/supp' $supplier $company)
Expect 'supplier cannot give itself a plan'         'deny'  (Patch 'suppliers/supp' $supplier @{ plan_id = 'premium' } -merge)
Expect 'supplier cannot verify itself'              'deny'  (Patch 'suppliers/supp' $supplier @{ verification_status = 'verified'; updated_at = $now } -merge)
Expect 'supplier cannot go pending without docs'    'deny'  (Patch 'suppliers/supp' $supplier @{ verification_status = 'pending'; updated_at = $now } -merge)
$product = @{ name = 'Ginger'; description = 'x'; category_id = 'c'; supplier_id = 'supp'; country = 'Nigeria'; unit = 'Per Metric Tonne'; image_url = ''; min_order = $null; is_active = $true; is_verified = $true; created_at = $now; updated_at = $now }
Expect 'unverified supplier cannot list products'   'deny'  (Patch 'products/p1' $supplier $product)

$doc = { param($uid, $name) @{ path = "verification_docs/$uid/$name.jpg"; url = "https://firebasestorage.googleapis.com/v0/b/x/o/$name.jpg"; name = "$name.jpg"; content_type = 'image/jpeg' } }
$verif = { param($docs) @{ status = 'submitted'; legal_name = 'Supp Ltd'; registration_number = 'RC 1'; tax_id = ''; address = '1 Road, Lagos'; country = 'Nigeria'; representative_name = 'Ade Supp'; representative_role = 'Director'; id_type = 'passport'; documents = $docs; attempts = 1; submitted_at = $now } }
$goodDocs = @{ idFront = (& $doc 'supp' 'front'); selfie = (& $doc 'supp' 'selfie'); businessCertificate = (& $doc 'supp' 'cac') }
Expect 'submission without a selfie is refused'     'deny'  (Patch 'verifications/supp' $supplier (& $verif @{ idFront = (& $doc 'supp' 'front'); businessCertificate = (& $doc 'supp' 'cac') }))
Expect 'documents must be the supplier''s own'      'deny'  (Patch 'verifications/supp' $supplier (& $verif @{ idFront = (& $doc 'memberA' 'front'); selfie = (& $doc 'supp' 'selfie'); businessCertificate = (& $doc 'supp' 'cac') }))
Expect 'buyers cannot submit verification'          'deny'  (Patch 'verifications/memberA' $memberA (& $verif @{ idFront = (& $doc 'memberA' 'front'); selfie = (& $doc 'memberA' 'selfie'); businessCertificate = (& $doc 'memberA' 'cac') }))
$submit = @(
  @{ update = @{ name = "projects/utradexa/databases/(default)/documents/verifications/supp"; fields = (F (& $verif $goodDocs)) } },
  @{ update = @{ name = "projects/utradexa/databases/(default)/documents/suppliers/supp"; fields = (F @{ verification_status = 'pending'; updated_at = $now }) }; updateMask = @{ fieldPaths = @('verification_status', 'updated_at') } }
)
Expect 'supplier submits docs and goes pending'     'allow' (Call 'POST' 'http://127.0.0.1:8085/v1/projects/utradexa/databases/(default)/documents:commit' $supplier @{ writes = $submit })
Expect 'other members cannot read the documents'    'deny'  (Get-Doc 'verifications/supp' $memberB)
Expect 'admin reads the submission'                 'allow' (Get-Doc 'verifications/supp' $adminX)
Expect 'supplier cannot approve itself'             'deny'  (Patch 'verifications/supp' $supplier @{ status = 'approved'; reviewed_at = $now; reviewed_by = 'supp' } -merge)
Expect 'admin approves the submission'              'allow' (Patch 'verifications/supp' $adminX @{ status = 'approved'; reviewed_at = $now; reviewed_by = 'adminX'; rejection_reason = $null } -merge)
Expect 'approved record is locked for the owner'    'deny'  (Patch 'verifications/supp' $supplier (& $verif $goodDocs))
Expect 'admin verifies the supplier'                'allow' (Patch 'suppliers/supp' $adminX @{ verification_status = 'verified' } -merge)

# --- Products moderation
function NewProduct($id, $count) {
  Call 'POST' $commit $supplier @{ writes = @(
    @{ update = @{ name = "projects/utradexa/databases/(default)/documents/products/$id"; fields = (F $product) } },
    @{ update = @{ name = "projects/utradexa/databases/(default)/documents/usage/supp"; fields = (F @{ product_month = $monthKey; products_this_month = $count }) } }
  ) }
}
Expect 'upload must use the monthly allowance'      'deny'  (Patch 'products/p0' $supplier $product)
Expect 'verified supplier lists a product'          'allow' (NewProduct 'p1' 1)
Expect 'second upload this month is allowed'        'allow' (NewProduct 'p2' 2)
Expect 'third upload this month is refused'         'deny'  (NewProduct 'p3' 3)
Expect 'admin hides the product'                    'allow' (Patch 'products/p1' $adminX @{ is_active = $false } -merge)
Expect 'admin cannot rewrite the listing'           'deny'  (Patch 'products/p1' $adminX @{ name = 'Edited' } -merge)
# --- Audit log
$log = @{ admin_id = 'adminX'; admin_email = 'x@test.com'; action = 'Test'; target = 't'; details = $null; at = $now }
Expect 'member cannot write the audit log'          'deny'  (Patch 'admin_logs/l1' $memberA $log)
Expect 'admin writes an audit entry'                'allow' (Patch 'admin_logs/l1' $adminX $log)
Expect 'audit entries cannot be edited'             'deny'  (Patch 'admin_logs/l1' $adminX @{ action = 'Changed' } -merge)
Expect 'members cannot read the audit log'          'deny'  (Get-Doc 'admin_logs/l1' $memberA)

# --- Message privacy
$cid = 'memberA_supp'
$commit = 'http://127.0.0.1:8085/v1/projects/utradexa/databases/(default)/documents:commit'
$writes = @(
  @{ update = @{ name = "projects/utradexa/databases/(default)/documents/conversations/$cid"; fields = (F @{ participant_ids = @('memberA', 'supp'); names = @{ memberA = 'A'; supp = 'S' }; last_message = 'hi'; last_sender_id = 'memberA'; updated_at = $now }) } },
  @{ update = @{ name = "projects/utradexa/databases/(default)/documents/conversations/$cid/messages/m1"; fields = (F @{ sender_id = 'memberA'; text = 'private'; kind = 'text'; meta = @{}; created_at = $now }) } }
)
$utc = (Get-Date).ToUniversalTime()
$week = [math]::Floor(([DateTimeOffset]$utc).ToUnixTimeMilliseconds() / 86400000 + 3) ; $week = [math]::Floor($week / 7)
$weekKey = [int][math]::Floor((([DateTimeOffset]$utc).ToUnixTimeMilliseconds() / 86400000 + 3) / 7)
$monthKey = $utc.Year * 12 + $utc.Month - 1
Expect 'new seller chat must use a weekly contact'  'deny'  (Call 'POST' $commit $memberA @{ writes = $writes })
$writes += @{ update = @{ name = "projects/utradexa/databases/(default)/documents/usage/memberA"; fields = (F @{ contact_week = $weekKey; contacts_this_week = 1 }) } }
Expect 'member starts a conversation'               'allow' (Call 'POST' $commit $memberA @{ writes = $writes })
Expect 'admin sees conversation metadata'           'allow' (Get-Doc "conversations/$cid" $adminX)
Expect 'admin cannot read message contents'         'deny'  (Get-Doc "conversations/$cid/messages/m1" $super)
# --- Plan allowances (Freemium: 2 new sellers / week, 2 uploads / month)
Expect 'counters can''t be reset'                    'deny'  (Patch 'usage/memberA' $memberA @{ contact_week = $weekKey; contacts_this_week = 0 })
Expect 'counters can''t jump ahead'                  'deny'  (Patch 'usage/memberA' $memberA @{ contact_week = $weekKey; contacts_this_week = 3 })
Expect 'others can''t read my counters'              'deny'  (Get-Doc 'usage/memberA' $memberB)
# memberA contacts 2 more suppliers: the second new seller is allowed, the third is not.
foreach ($s in 'suppB', 'suppC') { Patch "suppliers/$s" 'owner' @{ name = $s; country = 'Nigeria'; owner_id = $s; verification_status = 'verified'; category_ids = @() } | Out-Null }
function NewChat($other, $count) {
  $id = (@('memberA', $other) | Sort-Object) -join '_'
  $w = @(
    @{ update = @{ name = "projects/utradexa/databases/(default)/documents/conversations/$id"; fields = (F @{ participant_ids = @(@('memberA', $other) | Sort-Object); names = @{ memberA = 'A'; $other = 'S' }; last_message = 'hi'; last_sender_id = 'memberA'; updated_at = $now }) } },
    @{ update = @{ name = "projects/utradexa/databases/(default)/documents/conversations/$id/messages/m1"; fields = (F @{ sender_id = 'memberA'; text = 'hi'; kind = 'text'; meta = @{}; created_at = $now }) } },
    @{ update = @{ name = "projects/utradexa/databases/(default)/documents/usage/memberA"; fields = (F @{ contact_week = $weekKey; contacts_this_week = $count }) } }
  )
  Call 'POST' $commit $memberA @{ writes = $w }
}
Expect 'second new seller this week is allowed'     'allow' (NewChat 'suppB' 2)
Expect 'third new seller this week is refused'      'deny'  (NewChat 'suppC' 3)
Expect 'replying in an existing chat is unlimited'  'allow' (Patch "conversations/$cid/messages/m9" $memberA @{ sender_id = 'memberA'; text = 'reply'; kind = 'text'; meta = @{}; created_at = $now })
Patch 'plans/pro' 'owner' @{ name = 'Pro'; max_new_contacts_per_week = $null } | Out-Null
Patch 'users/memberB' 'owner' @{ role = 'buyer'; full_name = 'B'; email = 'b@test.com'; country = 'Nigeria'; plan_id = 'pro'; created_at = $now; updated_at = $now } | Out-Null
$idB = 'memberB_suppC'
Expect 'paid plans contact sellers freely'          'allow' (Call 'POST' $commit $memberB @{ writes = @(
  @{ update = @{ name = "projects/utradexa/databases/(default)/documents/conversations/$idB"; fields = (F @{ participant_ids = @('memberB', 'suppC'); names = @{ memberB = 'B'; suppC = 'S' }; last_message = 'hi'; last_sender_id = 'memberB'; updated_at = $now }) } },
  @{ update = @{ name = "projects/utradexa/databases/(default)/documents/conversations/$idB/messages/m1"; fields = (F @{ sender_id = 'memberB'; text = 'hi'; kind = 'text'; meta = @{}; created_at = $now }) } }
) })
Expect 'participant sends a storage photo'          'allow' (Patch "conversations/$cid/messages/m2" $memberA @{ sender_id = 'memberA'; text = 'Photo'; kind = 'image'; meta = @{ url = 'https://firebasestorage.googleapis.com/v0/b/x/o/a.jpg' }; created_at = $now })
Expect 'photo must be hosted on Storage'            'deny'  (Patch "conversations/$cid/messages/m3" $memberA @{ sender_id = 'memberA'; text = 'Photo'; kind = 'image'; meta = @{ url = 'https://evil.example/a.jpg' }; created_at = $now })
Expect 'participant signals typing'                 'allow' (Patch "conversations/$cid" $memberA @{ participant_ids = @('memberA', 'supp'); names = @{ memberA = 'A'; supp = 'S' }; last_message = 'hi'; last_sender_id = 'memberA'; updated_at = $now; typing = @{ memberA = $now } })
Expect 'outsider cannot signal typing'              'deny'  (Patch "conversations/$cid" $memberB @{ participant_ids = @('memberA', 'supp'); typing = @{ memberB = $now } })


# --- Deal rooms
$qid = 'rfq9_supp'
$docs = 'projects/utradexa/databases/(default)/documents'
Patch "quotes/$qid" 'owner' @{ rfq_id = 'rfq9'; rfq_title = 'Sesame'; buyer_id = 'memberA'; supplier_id = 'supp'; supplier_name = 'S'; price = 'USD 1,000'; lead_time = '2 weeks'; message = ''; status = 'submitted'; created_at = $now } | Out-Null
$deal = @{ quote_id = $qid; rfq_id = 'rfq9'; title = 'Sesame'; price = 'USD 1,000'; lead_time = '2 weeks'; buyer_id = 'memberA'; buyer_name = 'A'; supplier_id = 'supp'; supplier_name = 'S'; participant_ids = @('memberA', 'supp'); conversation_id = 'memberA_supp'; stage = 0; status = 'active'; steps = @{ '0' = @{ at = $now; by = 'memberA'; note = '' } }; created_at = $now; updated_at = $now }
Expect 'supplier cannot open a deal'                'deny'  (Patch "deals/$qid" $supplier $deal)
Expect 'buyer cannot open a deal before accepting'  'deny'  (Patch "deals/$qid" $memberA $deal)
$open = @(
  @{ update = @{ name = "$docs/quotes/$qid"; fields = (F @{ status = 'accepted' }) }; updateMask = @{ fieldPaths = @('status') } },
  @{ update = @{ name = "$docs/deals/$qid"; fields = (F $deal) } }
)
Expect 'buyer accepts quote and opens the deal'     'allow' (Call 'POST' $commit $memberA @{ writes = $open })
Expect 'supplier reads the deal'                    'allow' (Get-Doc "deals/$qid" $supplier)
Expect 'outsider cannot read the deal'              'deny'  (Get-Doc "deals/$qid" $memberB)
Expect 'buyer cannot reopen an accepted quote'      'deny'  (Patch "quotes/$qid" $memberA @{ status = 'submitted' } -merge)
$step = { param($n, $by, $status) @{ stage = $n; status = $status; steps = @{ '0' = @{ at = $now; by = 'memberA'; note = '' }; "$n" = @{ at = $now; by = $by; note = 'REF-1' } }; updated_at = $now } }
Expect 'buyer cannot confirm the proforma step'     'deny'  (Patch "deals/$qid" $memberA (& $step 1 'memberA' 'active') -merge)
Expect 'supplier cannot skip a step'                'deny'  (Patch "deals/$qid" $supplier (& $step 2 'supp' 'active') -merge)
Expect 'supplier confirms proforma'                 'allow' (Patch "deals/$qid" $supplier (& $step 1 'supp' 'active') -merge)
Expect 'supplier cannot change the agreed price'    'deny'  (Patch "deals/$qid" $supplier @{ price = 'USD 2,000'; updated_at = $now } -merge)
Expect 'buyer confirms payment'                     'allow' (Patch "deals/$qid" $memberA (& $step 2 'memberA' 'active') -merge)
Expect 'participant shares a document'              'allow' (Patch "deals/$qid/documents/d1" $supplier @{ name = 'PI.pdf'; url = 'https://firebasestorage.googleapis.com/v0/b/x/o/pi.pdf'; kind = 'proforma'; content_type = 'application/pdf'; uploaded_by = 'supp'; created_at = $now })
Expect 'outsider cannot share a document'           'deny'  (Patch "deals/$qid/documents/d2" $memberB @{ name = 'x.pdf'; url = 'https://firebasestorage.googleapis.com/v0/b/x/o/x.pdf'; kind = 'other'; content_type = 'application/pdf'; uploaded_by = 'memberB'; created_at = $now })
Expect 'outsider cannot read deal documents'        'deny'  (Get-Doc "deals/$qid/documents/d1" $memberB)
Expect 'supplier cannot inflate deals completed'    'deny'  (Patch 'suppliers/supp' $supplier @{ deals_completed = 99 } -merge)
Expect 'buyer cancels before shipping'              'allow' (Patch "deals/$qid" $memberA @{ status = 'cancelled'; cancelled_by = 'memberA'; cancel_reason = 'Changed plans'; updated_at = $now } -merge)
Expect 'no steps after cancellation'                'deny'  (Patch "deals/$qid" $supplier (& $step 3 'supp' 'active') -merge)
# --- Reviews (only the buyer of a completed deal, once)
Patch 'deals/done1' 'owner' @{ quote_id = 'done1'; buyer_id = 'memberA'; supplier_id = 'supp'; participant_ids = @('memberA', 'supp'); status = 'completed'; stage = 5; title = 'Sesame' } | Out-Null
Patch 'deals/open1' 'owner' @{ quote_id = 'open1'; buyer_id = 'memberA'; supplier_id = 'supp'; participant_ids = @('memberA', 'supp'); status = 'active'; stage = 2; title = 'Sesame' } | Out-Null
$review = { param($deal, $by, $stars) @{ deal_id = $deal; supplier_id = 'supp'; buyer_id = $by; buyer_name = 'A'; rating = $stars; comment = 'Good'; deal_title = 'Sesame'; created_at = $now } }
Expect 'cannot review an unfinished deal'           'deny'  (Patch 'reviews/open1' $memberA (& $review 'open1' 'memberA' 5))
Expect 'supplier cannot review itself'              'deny'  (Patch 'reviews/done1' $supplier (& $review 'done1' 'supp' 5))
Expect 'rating must be 1 to 5'                      'deny'  (Patch 'reviews/done1' $memberA (& $review 'done1' 'memberA' 9))
Expect 'buyer reviews a completed deal'             'allow' (Patch 'reviews/done1' $memberA (& $review 'done1' 'memberA' 5))
Expect 'reviews can''t be edited afterwards'        'deny'  (Patch 'reviews/done1' $memberA (& $review 'done1' 'memberA' 1))
Expect 'anyone can read reviews'                    'allow' (Get-Doc 'reviews/done1' $null)
Expect 'supplier cannot set its own rating'         'deny'  (Patch 'suppliers/supp' $supplier @{ rating_sum = 50; rating_count = 10 } -merge)

# --- Email settings
$mailCfg = @{ enabled = $true; host = 'smtp.gmail.com'; port = 465; secure = $true; user = 'x@gmail.com'; from_name = 'U-TRADE'; from_email = 'x@gmail.com'; app_url = 'https://utradexa.web.app'; has_password = $true }
Expect 'members cannot change email settings'       'deny'  (Patch 'mail_settings/config' $memberA $mailCfg)
Expect 'admin saves email settings'                 'allow' (Patch 'mail_settings/config' $adminX $mailCfg)
Expect 'members cannot read email settings'         'deny'  (Get-Doc 'mail_settings/config' $memberA)
Expect 'admin sets the SMTP password'               'allow' (Patch 'mail_settings/secrets' $adminX @{ smtp_password = 'app-pass'; updated_at = $now })
Expect 'nobody can read the SMTP password'          'deny'  (Get-Doc 'mail_settings/secrets' $adminX)
Expect 'member turns email alerts off'              'allow' (Patch 'users/memberA/settings/notifications' $memberA @{ email = $false } -merge)
Expect 'alert settings must be on/off'              'deny'  (Patch 'users/memberA/settings/notifications' $memberA @{ email = 'maybe' } -merge)
# --- Payments (documents seeded with the emulator's rule-bypassing "owner" token)
$pub = @{ paystack = @{ enabled = $true; test_mode = $true; public_key = 'pk_test_x'; secret_hint = '•••• 1234' }; flutterwave = @{ enabled = $false }; return_url = $null }
Expect 'member cannot change payment settings'      'deny'  (Patch 'payment_settings/public' $memberA $pub)
Expect 'admin saves public payment settings'        'allow' (Patch 'payment_settings/public' $adminX $pub)
Expect 'guests can read public payment settings'    'allow' (Get-Doc 'payment_settings/public' $null)
Expect 'admin saves secret keys'                    'allow' (Patch 'payment_settings/secrets' $adminX @{ paystack_secret_key = 'sk_test_secret' })
Expect 'nobody can read secret keys (even admins)'  'deny'  (Get-Doc 'payment_settings/secrets' $super)
Expect 'member cannot write secret keys'            'deny'  (Patch 'payment_settings/secrets' $memberA @{ paystack_secret_key = 'sk_test_evil' })
Expect 'unknown secret fields are rejected'         'deny'  (Patch 'payment_settings/secrets' $adminX @{ stolen = 'x' })
Patch 'payments/pay1' 'owner' @{ uid = 'memberA'; plan_id = 'pro'; amount = 25000; currency = 'NGN'; status = 'success' } | Out-Null
Patch 'subscriptions/memberA' 'owner' @{ plan_id = 'pro'; status = 'active' } | Out-Null
Expect 'member reads own payment'                   'allow' (Get-Doc 'payments/pay1' $memberA)
Expect 'member cannot read others'' payments'       'deny'  (Get-Doc 'payments/pay1' $memberB)
Expect 'admin reads payments'                       'allow' (Get-Doc 'payments/pay1' $adminX)
Expect 'member cannot fake a payment'               'deny'  (Patch 'payments/pay2' $memberA @{ uid = 'memberA'; status = 'success' })
Expect 'member reads own subscription'              'allow' (Get-Doc 'subscriptions/memberA' $memberA)
Expect 'member cannot extend own subscription'      'deny'  (Patch 'subscriptions/memberA' $memberA @{ plan_id = 'premium'; status = 'active' })
$out
"---"
"$($out.Count) checks, $fails failed"
if ($fails -gt 0) { exit 1 }
