import CancelIsolatedIndex
import CancelIsolatedCheck
import CancelGateResult

namespace Program.CancelIsolatedBank
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open AccountView (keyPtr dataPtr)
open GovernInput (Frame keyAfter after)
open CancelGateResult (Ready)
open CancelGateInput (slots rows)
open CancelIsolatedIndex (count cursor First)
open CollectSequence (bind)
variable {s t u v : SvmState} {p len height i : Ptr} {xs : List SerializedAccSpec}
    {e : Governance.Env} {packed : Bool} {used : Nat}

def target (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) := key (rows s p xs).exec 10
def position (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (i : Ptr) :=
  BankTable.record s p xs (7+i.toNat)
def search (p : Ptr) (xs : List SerializedAccSpec) :=
  CancelIsolatedIndex.find p xs (dataPtr (accPtr p xs 5))
def check (p len : Ptr) (xs : List SerializedAccSpec) (i : Ptr) :=
  let x := slots p xs len
  CancelIsolated.check (cursor p xs i) (keyPtr x.ma) (dataPtr x.exec) (dataPtr x.market) x.pid
def load (p len : Ptr) (xs : List SerializedAccSpec) :=
  let x := slots p xs len
  CancelIsolated.load (accPtr p xs 7) (count xs) (keyPtr x.ma) (dataPtr x.exec)
    (dataPtr x.market) x.pid

def Hit (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (i : Ptr) :=
  First s p xs (target s p xs) i

def Service (s t : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (e : Governance.Env) :=
  let x := slots p xs len
  let y := rows s p xs
  ∀ i, Hit s p xs i → CancelIsolatedCheck.Service t (cursor p xs i) (keyPtr x.ma)
    x.pid e y.ma (position s p xs i) y.market

def Valid (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (e : Governance.Env) (i : Ptr) :=
  let y := rows s p xs
  CancelIsolatedCheck.Valid e y.ma (position s p xs i) y.exec y.market

variable (h : CancelGateRaw.Runtime s p xs len e) (ready : Ready s p xs len height e packed)
    (fr : Frame s t used)
include h ready fr

theorem keyAt : AccountImage.KeyAt t (dataPtr (accPtr p xs 5)+10) (target s p xs) := by
  have im := CancelGateInput.images (CancelGateRaw.input h ready.1)
  exact AccountImage.asKey (after im.exec fr).bytes 10 (by rw [im.execSize];decide)

theorem found (op : search p xs t = .ok i u) : Hit s p xs i ∧ u = t :=
  CancelIsolatedIndex.selected h.bank fr ready.1.1 (keyAt h ready fr) op

omit ready in
theorem skip (hit : Hit s p xs i) :
    Input.skipAccounts (accPtr p xs 7) i t = .ok (cursor p xs i) t :=
  PlacementSeekWindow.advance h.bank fr rfl (Nat.le_of_lt hit.1)

theorem input (room : 112 ≤ t.stackSp.toNat) (hit : Hit s p xs i) :
    let x := slots p xs len
    let y := rows s p xs
    CancelIsolatedCheck.Input t (cursor p xs i) (keyPtr x.ma) x.exec x.market x.pid
      e y.ma (position s p xs i) y.exec y.market := by
  have im := CancelGateInput.images (CancelGateRaw.input h ready.1)
  exact ⟨LaneEndWitnessHeader.account h.bank fr hit.1 hit.2.1,
    keyAfter im.ma.info.address fr,after im.exec fr,after im.market fr,keyAfter im.program fr,
    im.execSize,im.marketSize,room⟩

variable (room : 112 ≤ t.stackSp.toNat) (svc : Service s t p len xs e)
include room svc

theorem checked (hit : Hit s p xs i) :
    GovernCheck.Spec t (check p len xs i t) 112 (Valid s p xs e i) :=
  CancelIsolatedCheck.checked (input h ready fr room hit) (svc i hit)

/-- The successful direction does not presuppose any particular
remaining-account markers, account data or key order. -/
theorem loaded (ok : load p len xs t = .ok i u) :
    search p xs t = .ok i t ∧ Hit s p xs i ∧ Valid s p xs e i ∧ Frame t u 112 := by
  rw [load,CancelIsolated.load,bind_ok_iff] at ok
  obtain ⟨j,w,look,next⟩ := ok
  obtain ⟨hit,same⟩ := found h ready fr look
  subst w
  rw [bind (skip h fr hit),bind_ok_iff] at next
  obtain ⟨⟨⟩,v,step,ret⟩ := next
  obtain ⟨rfl,rfl⟩ := (pure_ok_iff ..).mp ret
  have spec := checked h ready fr room svc hit
  exact ⟨look,hit,spec.iff.mp ⟨_,step⟩,spec.frame _ step⟩

theorem accepted : (∃ u, load p len xs t = .ok i u) ↔
    search p xs t = .ok i t ∧ Valid s p xs e i := by
  constructor
  · rintro ⟨u,ok⟩
    obtain ⟨look,_,valid,_⟩ := loaded h ready fr room svc ok
    exact ⟨look,valid⟩
  · rintro ⟨look,valid⟩
    have hit := (found h ready fr look).1
    obtain ⟨u,step⟩ := (checked h ready fr room svc hit).iff.mpr valid
    refine ⟨u,?_⟩
    change (search p xs >>= fun j => do
      let a ← Input.skipAccounts (accPtr p xs 7) j
      CancelIsolated.check a (keyPtr (accPtr p xs 4)) (dataPtr (accPtr p xs 5))
        (dataPtr (accPtr p xs 2)) (OwnerPair.program p xs len)
      pure j) t = .ok i u
    rw [bind look,bind (skip h fr hit)]
    change (check p len xs i >>= fun _ => pure i) t = _
    rw [bind step];rfl

end Program.CancelIsolatedBank
