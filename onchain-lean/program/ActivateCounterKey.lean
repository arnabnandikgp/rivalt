import ActivateShards

namespace Program.ActivateCounterKey
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage AccountImage

def seeds (m f : Raw) := [Creation.seed "fee_counter",asBytes m.account.key,[byte f 10]]

abbrev buf (s : SvmState) := s.stackSp-104

def args (s : SvmState) (mp acc : Ptr) :=
  let p := buf s
  let t := {s with stackSp := p}
  let t := (t.writeU64 (p+48) 0x6e756f635f656566).writeU32 (p+56) 0x726574
  let t := OwnerScratch.pair t p 0 (p+48) 11
  let t := OwnerScratch.pair t p 16 (AccountView.keyPtr mp) 32
  OwnerScratch.pair t p 32 (AccountView.dataPtr acc+10) 1

def search (s : SvmState) (mp acc pid : Ptr) :=
  let p := buf s
  tryFindProgramAddress p 3 pid (p+64) (p+96) (args s mp acc)

def result (p : Ptr) (step : SvmStep UInt64) : Option (Key × UInt8) :=
  match step with
  | .err _ _ => none
  | .ok rc u => if rc = 0 then
      some (BitVec.ofNat 256 (decode (pub (readPubkey u (p+64)))),u.readU8 (p+96))
    else none

def find (mp acc pid : Ptr) : SolanaM Unit := do
  let a := AccountView.dataPtr acc
  let p ← stackAlloc 104
  storeU64 p 48 0x6e756f635f656566
  storeU32 p 56 0x726574
  Owner.seed p 0 (p+48) 11
  Owner.seed p 16 (AccountView.keyPtr mp) 32
  Owner.seed p 32 (a+10) 1
  SolanaM.require ((← tryFindProgramAddress p 3 pid (p+64) (p+96)) == 0) 6013
  requireKeyEq (p+64) (AccountView.keyPtr acc) 6013
  SolanaM.require ((← loadU8 p 96) == (← loadU8 a 9)) 6013

structure Linked (s : SvmState) (mp acc pid : Ptr) (m f : Raw) (e : Env) : Prop where
  image : GovernInput.Image s acc f
  size : f.data.length = 59
  market : Address.Stored s (AccountView.keyPtr mp) m.account.key
  id : Address.Stored s pid e.runtime.clearing
  address : e.derive (seeds m f) = result (buf s) (search s mp acc pid)
  frame : ∀ u, search s mp acc pid = .ok 0 u → GovernInput.Frame s u 104

theorem found {s : SvmState} {mp acc pid : Ptr} {m f : Raw} {e : Env}
    (h : Linked s mp acc pid m f e) (t : SvmState) :
    find mp acc pid s = .ok () t ↔ e.derive (seeds m f) = some (f.account.key,byte f 9) ∧
      search s mp acc pid = .ok 0 t := by
  have alloc : stackAlloc 104 s = .ok (buf s) {s with stackSp := buf s} := rfl
  have step : find mp acc pid s =
      match search s mp acc pid with
      | .ok rc u => (do
          SolanaM.require (rc == 0) 6013
          requireKeyEq (buf s+64) (AccountView.keyPtr acc) 6013
          SolanaM.require ((← loadU8 (buf s) 96) == (← loadU8 (AccountView.dataPtr acc) 9))
            6013 : SolanaM Unit) u
      | .err code u => .err code u := by
    simp only [find,Bind.bind,SolanaM.bind,alloc,Owner.seed,storeU32,rawStoreU32,storeU64,rawStoreU64,
      search,args,OwnerScratch.pair]
    cases ret : search s mp acc pid <;> unfold search args OwnerScratch.pair at ret <;> rw [ret]
  rw [step,h.address]
  cases call : search s mp acc pid with
  | err => simp [result]
  | ok rc u =>
    by_cases zero : rc = 0
    · subst rc
      have frame := h.frame u call
      have eq := keyEq (Address.resultKey u (buf s+64))
        (GovernInput.keyAfter h.image.info.address frame).bytes.data
      have data := OwnerScratch.keepInput h.image.bytes h.image.above (GovernInput.below frame)
      have b : u.mem (AccountView.dataPtr acc+9) = byte f 9 :=
        asByte data 9 (by rw [h.size];decide)
      simp [bind_ok_iff,OwnerContext.one,require_ok_iff,requireKeyEq_ok_iff,result,eq,and_assoc]
      grind
    · simp [bind_ok_iff,OwnerContext.one,require_ok_iff,result,zero]


theorem existsCall {s : SvmState} {mp acc pid : Ptr} {m f : Raw} {e : Env}
    (h : Linked s mp acc pid m f e) (ok : e.derive (seeds m f) = some (f.account.key,byte f 9)) :
    ∃ t, search s mp acc pid = .ok 0 t := by
  rw [h.address] at ok
  cases step : search s mp acc pid with
  | err => rw [step] at ok;contradiction
  | ok rc u =>
    rw [step,result] at ok
    split at ok
    · next z => exact ⟨u,by rw [z]⟩
    · contradiction

end Program.ActivateCounterKey
