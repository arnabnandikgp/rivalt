import RegisterGuard
import CreateSettle

namespace Program.RegisterNode
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance AccountImage OwnerImage OwnerScratch CreateFresh CreateBank

/-! Directory allocations need six seeds before the bump, unlike
Create.find. The signer group is at byte 112. The final header reads
the bump at byte 160 after the System call. -/

abbrev tag : Ptr := 0x8c8c9b403a5a808b
def lookup (s : SvmState) (buf pid : Ptr) :=
  tryFindProgramAddress buf 6 pid (buf+128) (buf+160) s

def result (buf : Ptr) (step : SvmStep UInt64) : Option (Key × UInt8) :=
  match step with
  | .err _ _ => none
  | .ok rc u => if rc = 0 then
      some (BitVec.ofNat 256 (decode (pub (readPubkey u (buf+128)))),u.readU8 (buf+160))
    else none

def signer (u : SvmState) (buf : Ptr) :=
  pair (pair u buf 96 (buf+160) 1) buf 112 buf 7

def prepare (d pid buf : Ptr) : SolanaM Unit := do
  Owner.check ((← tryFindProgramAddress buf 6 pid (buf+128) (buf+160)) == 0)
  requireKeyEq (buf+128) (AccountView.keyPtr d)
  Owner.seed buf 96 (buf+160) 1
  Owner.seed buf 112 buf 7

def Open (s w : SvmState) (g d sys pid buf : Ptr) (b : UInt8) :=
  ∃ u, lookup s buf pid = .ok 0 u ∧ u.readU8 (buf+160) = b ∧
    prepare d pid buf s = .ok () (signer u buf) ∧
    Create.invoke g d sys pid 34 (buf+16) (signer u buf) = .ok () w

abbrev header (w : SvmState) (d : Ptr) (b : UInt8) :=
  CreateStore.header w (AccountView.dataPtr d) tag b

theorem ready {s : SvmState} {d pid buf : Ptr} {key : Key}
    (image : ∀ u, lookup s buf pid = .ok 0 u → KeyAt u (AccountView.keyPtr d) key)
    (post : SvmState) :
    prepare d pid buf s = .ok () post ↔
      ∃ u, lookup s buf pid = .ok 0 u ∧
        result buf (lookup s buf pid) = some (key,u.readU8 (buf+160)) ∧ post = signer u buf := by
  have step : prepare d pid buf s =
      match lookup s buf pid with
      | .err code t => .err code t
      | .ok rc u => (do
        Owner.check (rc == 0)
        requireKeyEq (buf+128) (AccountView.keyPtr d)
        Owner.seed buf 96 (buf+160) 1
        Owner.seed buf 112 buf 7 : SolanaM Unit) u := by
    simp only [prepare,Bind.bind,SolanaM.bind,lookup]
    cases tryFindProgramAddress buf 6 pid (buf+128) (buf+160) s <;> rfl
  rw [step]
  cases call : lookup s buf pid with
  | err => simp
  | ok rc u =>
    by_cases zero : rc = 0
    · subst rc
      have eq := keyEq (Address.resultKey u (buf+128)) (image _ call)
      have seedEq (p off v n : Ptr) (a : SvmState) :
          Owner.seed p off v n a = .ok () (pair a p off v n) := rfl
      simp [bind_ok_iff,OwnerContext.one,Owner.check,require_ok_iff,requireKeyEq_ok_iff,result,eq,
        seedEq,signer,and_assoc,exists_and_left,exists_eq_left]
      exact fun _ => eq_comm
    · simp [bind_ok_iff,Owner.check,require_ok_iff,result,zero]

structure Mapping (s args : SvmState) (g d sys pid buf : Ptr) (e : Env) (o a y : Raw)
    (seeds : List Bytes) : Prop where
  derives : e.derive seeds = result buf (lookup args buf pid)
  image : ∀ u, lookup args buf pid = .ok 0 u → KeyAt u (AccountView.keyPtr d) a.account.key
  schedule : ∀ u, lookup args buf pid = .ok 0 u → (signer u buf).rent = s.rent
  bank : Ready o a y 0 → ∀ u, lookup args buf pid = .ok 0 u →
    prepare d pid buf args = .ok () (signer u buf) →
    Bank (signer u buf) g d sys pid 34 (buf+16) o.account.key e.runtime.clearing (funds s g)
  bump : ∀ b w, Open args w g d sys pid buf b → w.readU8 (buf+160) = b

variable {s args w : SvmState} {g d sys pid buf : Ptr} {e : Env}
    {o a y : Raw} {seeds : List Bytes} {b : UInt8}

theorem paid (h : Mapping s args g d sys pid buf e o a y seeds)
    (fresh : Ready o a y 0) (op : Open args w g d sys pid buf b) :
    e.derive seeds = some (a.account.key,b) ∧ cost s 34 ≤ funds s g ∧
    Allocated w g d pid 34 o.account.key e.runtime.clearing (funds s g) (cost s 34) := by
  obtain ⟨u,found,rfl,pre,call⟩ := op
  obtain ⟨v,same,addr,_⟩ := (ready h.image _).mp pre
  rw [found] at same
  cases same
  have paid := created (h.bank fresh u found pre) call
  unfold cost at paid
  rw [h.schedule u found] at paid
  exact ⟨h.derives.trans addr,paid⟩

theorem funded (h : Mapping s args g d sys pid buf e o a y seeds) (fresh : Ready o a y 0)
    (address : e.derive seeds = some (a.account.key,b)) (budget : cost s 34 ≤ funds s g) :
    ∃ w, Open args w g d sys pid buf b := by
  rw [h.derives] at address
  have found : ∃ u, lookup args buf pid = .ok 0 u ∧ u.readU8 (buf+160) = b := by
    cases eq : lookup args buf pid with
    | err => rw [eq] at address;contradiction
    | ok rc u =>
      rw [eq,result] at address
      split at address
      · next zero =>
        exact ⟨u,by rw [zero],(Prod.mk.inj (Option.some.inj address)).2⟩
      · contradiction
  obtain ⟨u,call,eq⟩ := found
  have pre := (ready h.image (signer u buf)).mpr ⟨u,call,by rw [eq];exact address,rfl⟩
  obtain ⟨w,done⟩ := (CreateBank.funded (h.bank fresh u call pre)).mpr
    (by unfold cost;rw [h.schedule u call];exact budget)
  exact ⟨w,u,call,eq,pre,done⟩

theorem allocate (h : Mapping s args g d sys pid buf e o a y seeds) (post : SvmState) :
    Register.allocate g d sys pid buf args = .ok () post ↔
      ∃ b w, Open args w g d sys pid buf b ∧ post = header w d b := by
  have parts : Register.allocate g d sys pid buf = (do
      prepare d pid buf
      Create.invoke g d sys pid 34 (buf+16)
      Create.init d tag (← loadU8 buf 160) : SolanaM Unit) := by
    simp only [prepare,GovernRole.assoc]
    rfl
  have init (w : SvmState) (b : UInt8) : Create.init d tag b w = .ok () (header w d b) := rfl
  rw [parts]
  simp only [bind_ok_iff,OwnerContext.one,loadU8,rawLoadU8,SvmStep.ok.injEq,init]
  constructor
  · rintro ⟨t,pre,w,call,x,v,⟨rfl,rfl⟩,_,rfl⟩
    obtain ⟨u,found,_,rfl⟩ := (ready h.image _).mp pre
    have op : Open args w g d sys pid buf (u.readU8 (buf+160)) := ⟨u,found,rfl,pre,call⟩
    exact ⟨_,_,op,by rw [h.bump _ _ op]⟩
  · rintro ⟨b,w,op,rfl⟩
    have bump := h.bump b w op
    obtain ⟨u,_,_,pre,call⟩ := op
    exact ⟨_,pre,w,call,_,_,⟨rfl,rfl⟩,trivial,by rw [bump]⟩

end Program.RegisterNode
