import CreateLayoutStore

namespace Program.CreateLayoutGuard
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance GovernInput GovernCheck

/-! The layout entry authenticates the protocol first, then the market.
These record and key checks do not consume the payer's funds. -/

structure Protocol (s : SvmState) (g p pid : Ptr) (e : Env) (a c : Raw) : Prop where
  info : Image s p c
  key : Address.Stored s (AccountView.keyPtr g) a.account.key
  id : Address.Stored s pid e.runtime.clearing
  size : c.data.length = 42
  room : 72 ≤ s.stackSp.toNat
  address : Derives e c [[99,102,103]] (GovernLookup.protocolResult s p pid)

def Root (e : Env) (a c : Raw) :=
  Governance.record e c [[99,102,103]] 42 [45,39,101,43,115,72,131,40] ∧ key c 10 = a.account.key

theorem protocol {s : SvmState} {g p pid : Ptr} {e : Env} {a c : Raw}
    (h : Protocol s g p pid e a c) :
    Spec s (Create.protocolRecord g p pid s) 72 (Root e a c) := by
  have first (t : SvmState) := GovernInput.record (e := e) (t := t) h.info h.id 42
    0x288348732b65272d h.size (by rw [h.size];decide)
  have lookup := GovernLookup.protocol h.info h.room h.address
  let rest := requireKeyEq (AccountView.dataPtr p+10) (AccountView.keyPtr g)
  have last (t : SvmState) (_ : GovernLookup.protocolKey p pid s = .ok () t)
      (frame : Frame s t 72) : Spec t (rest t) 0 (key c 10 = a.account.key) := by
    apply asSpec
    intro u
    unfold rest
    rw [requireKeyEq_ok_iff]
    exact and_congr (GovernInput.linked (after h.info frame) (keyAfter h.key frame)
      10 (by rw [h.size];decide)) Iff.rfl
  have parts : Create.protocolRecord g p pid =
      (Govern.record p pid 42 0x288348732b65272d >>= fun _ =>
        GovernLookup.protocolKey p pid >>= fun _ => rest) := by
    simp only [GovernLookup.protocolKey,GovernRole.assoc]
    rfl
  rw [parts]
  apply GovernCheck.change (before first (combine lookup last))
  simp only [Root,GovernContract.record_iff,GovernContract.Record,Header,and_assoc]
  rfl

structure Market (s : SvmState) (m pid : Ptr) (e : Env) (a : Raw) : Prop where
  info : Image s m a
  id : Address.Stored s pid e.runtime.clearing
  size : a.data.length = 83
  room : 88 ≤ s.stackSp.toNat
  address : Derives e a [[109,97,114,107,101,116],field a 42 4]
    (GovernLookup.marketResult s m pid)

def Listed (e : Env) (a : Raw) :=
  Governance.record e a [Creation.seed "market",field a 42 4] 83 [219,190,213,55,0,227,198,154] = true

theorem listed {s : SvmState} {m pid : Ptr} {e : Env} {a : Raw} (h : Market s m pid e a) :
    Spec s (Create.marketRecord m pid s) 88 (Listed e a) := by
  have first (t : SvmState) := GovernInput.record (e := e) (t := t) h.info h.id 83
    0x9ac6e30037d5bedb h.size (by rw [h.size];decide)
  have lookup := GovernLookup.market h.info h.room h.address
  have parts : Create.marketRecord m pid =
      (Govern.record m pid 83 0x9ac6e30037d5bedb >>= fun _ => GovernLookup.marketKey m pid) := rfl
  rw [parts]
  apply GovernCheck.change (before first lookup)
  simp only [Listed,GovernContract.record_iff,GovernContract.Record,Header,and_assoc]
  rfl

end Program.CreateLayoutGuard
