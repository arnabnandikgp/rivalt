import SweepFeesLayout
import SweepFeesPrepare

namespace Program.SweepFeesDecision
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open SweepFeesRule
variable {s t u v w : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open SweepFeesWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open GovernInput (Frame keyAfter)
open BankSlot (Slot)
open StartInput (Input)
open BankTable (descriptor member)
open SweepFeesInit (Images identify)
open SweepFeesWire (witnesses init)
variable {i j m : Nat} {r : Row}
open BankWire (message)
open SweepFeesWire (suffix route run)
open SweepFeesInput (Originals)
open SweepFeesEffect (Written)
open GovernProof (Success)
variable {ev : List Bytes}

theorem rowsOf (n : rows.length = 15) : ∃ b : Bundle, rows = b.list := by
  match rows with
  | [d,m,i,mint,a,v,l,x,w,f,tok,c0,c1,c2,c3] => exact ⟨⟨d,m,i,mint,a,v,l,x,w,f,tok,c0,c1,c2,c3⟩,rfl⟩
  | [] | [_] | [_,_] | [_,_,_] | [_,_,_,_] | [_,_,_,_,_] | [_,_,_,_,_,_] | [_,_,_,_,_,_,_] | [_,_,_,_,_,_,_,_] | [_,_,_,_,_,_,_,_,_] | [_,_,_,_,_,_,_,_,_,_] | [_,_,_,_,_,_,_,_,_,_,_] | [_,_,_,_,_,_,_,_,_,_,_,_] | [_,_,_,_,_,_,_,_,_,_,_,_,_] | [_,_,_,_,_,_,_,_,_,_,_,_,_,_] | _::_::_::_::_::_::_::_::_::_::_::_::_::_::_::_::_ => simp at n

theorem shape (op : SweepFeesRule.unpack rows = some b) : rows = b.list := by
  unfold SweepFeesRule.unpack at op
  split at op
  · cases op;rfl
  · contradiction

theorem attempted :
    attempt rt msg b.list = some (out,ev) ↔
      admit rt msg b ∧ out = (result b).list ∧ ev = events b := by
  have dec : SweepFeesRule.unpack b.list = some b := by cases b;rfl
  simp only [attempt,dec,Bind.bind,Option.bind_eq_some_iff,guard,Option.some.injEq,exists_eq_left']
  split
  · rename_i ok
    rw [and_iff_right ok]
    simp [eq_comm]
  · rename_i no
    simp [no]

theorem projected (h : attempt rt msg rows = some (out,ev)) :
    ∃ b : Bundle, rows = b.list ∧ admit rt msg b ∧ out = (result b).list ∧ ev = events b := by
  cases eq : SweepFeesRule.unpack rows with
  | none => simp [attempt,eq] at h
  | some b =>
    have same := shape eq
    rw [same] at h
    exact ⟨b,same,attempted.mp h⟩

theorem calls :
    called rt msg b.list = some (call b) ↔ proposed rt msg b := by
  have dec : SweepFeesRule.unpack b.list = some b := by cases b;rfl
  simp only [called,dec,Bind.bind,Option.bind_eq_some_iff,guard,Option.some.injEq,exists_eq_left']
  split
  · rename_i ok
    simp
    exact ok
  · rename_i no
    simp [no]

theorem enter (bank : BankObserved.Input s p xs len) :
    SweepFees.entry p s = .ok () t ↔ selected (message s p xs len) ∧ xs.length = 15 ∧
      ∃ u, init (slots p len xs) s = .ok () u ∧ suffix (slots p len xs) u = .ok () t := by
  rw [SweepFeesWire.decode bank]
  split
  · next sel =>
    rw [and_iff_right sel]
    split
    · next many =>
      rw [SweepFeesWire.parsed bank many,SweepFeesWire.path,←UInt64.toNat_inj,
        MakerRoute.countEq bank.wire,show (15:Ptr).toNat = 15 by rfl]
    · next few =>
      exact iff_of_false (by intro h;contradiction) (fun h => few (by rw [h.1];decide))
  · next no => simp [no]

theorem suffixOk (h : Input s p len xs rt b.list) (fr : Frame s t 808) :
    suffix (slots p len xs) t = .ok () u ↔ ∃ v,
    witnesses (slots p len xs) t = .ok () v ∧ run (slots p len xs) v = .ok () u := by
  rw [SweepFeesWire.next h.bank (SweepFeesInput.count h) fr,bind_ok_iff,OwnerContext.one]

end Program.SweepFeesDecision
