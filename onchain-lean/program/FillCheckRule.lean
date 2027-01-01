import FillCheck
import FillSplitRead

namespace Program.FillCheckRule
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open FillIntent (priced)
variable {s t : SvmState} {p len n a b c x y z : Ptr} {msg : Bytes}
variable {explicit : Bool}
open FillIntentRows (Shape count)
open FillSplitRead (matchesAt)
open FillIntentPrice (AllowedAt)
open RouteAccepted (Images)
open FillCheck (test)
variable {sa mb actor m r d gen slot now : Ptr} {signing market ma record risk : Raw} {who : Key}

/-- Success connects the proposed allocation to the signed terms. The
quantity and payment bounds are unbounded naturals in this specification. -/
def Terms (msg : Bytes) (signing market ma record risk : Raw) (who : Key)
    (gen slot now : Ptr) (explicit : Bool) (a b c x y z : Ptr) :=
  Shape msg ∧ RouteRule.Valid msg signing market ma record risk who gen slot.toNat now.toBitVec.toInt ∧
  RestingRows.Valid msg 116 (PlaceTerms.word msg 40) explicit (count msg) ∧
  matchesAt msg explicit a b c ∧ AllowedAt msg a b c x y z

theorem yes {f : SolanaM Bool} {g : SolanaM Unit} {P Q : Prop}
    (read : ∀ u, f s = .ok true u ↔ P ∧ u = s)
    (next : g s = .ok () t ↔ Q ∧ t = s) :
    (do SolanaM.require (← f) 6026; g) s = .ok () t ↔ (P ∧ Q) ∧ t = s := by
  simp only [bind_ok_iff,OwnerContext.one,require_ok_iff]
  constructor
  · rintro ⟨_,_,get,_,⟨rfl,rfl⟩,go⟩
    obtain ⟨ok,rfl⟩ := (read _).mp get
    exact ⟨⟨ok,(next.mp go).1⟩,(next.mp go).2⟩
  · rintro ⟨⟨ok,pass⟩,same⟩
    exact ⟨true,s,(read _).mpr ⟨ok,rfl⟩,s,⟨rfl,rfl⟩,next.mpr ⟨pass,same⟩⟩

theorem guard (im : BytesAt s p msg) (fmt : Shape msg) :
    (do SolanaM.require (← priced p a b c x y z) 6026) s = .ok () t ↔
      AllowedAt msg a b c x y z ∧ t = s := by
  simp only [bind_ok_iff,require_ok_iff]
  constructor
  · rintro ⟨_,_,get,rfl,rfl⟩
    exact (FillIntentPrice.pricedIff im fmt).mp get
  · intro ok
    exact ⟨true,t,(FillIntentPrice.pricedIff im fmt).mpr ok,rfl,rfl⟩

theorem complete (im : BytesAt s p msg) (size : len.toNat = msg.length)
    (h : Images s sa mb actor m r d signing market ma record risk who) :
    test p len sa mb actor m r d gen slot now explicit a b c x y z s = .ok () t ↔
      Terms msg signing market ma record risk who gen slot now explicit a b c x y z ∧ t = s := by
  have run (fmt : Shape msg) (n : Ptr) (num : n.toNat = count msg) :=
    RestingRows.first (fun _ => RouteRule.result
      (RouteAccepted.verify (gen:=gen) (slot:=slot) (now:=now) im (by have := fmt.1;omega) h))
      (RestingRows.first (fun _ => FillIntentRows.checked (explicit:=explicit) im fmt num)
        (yes (fun _ => FillSplitRead.checked (a:=a) (b:=b) (c:=c) (explicit:=explicit) im fmt num)
          (guard (t:=t) (a:=a) (b:=b) (c:=c) (x:=x) (y:=y) (z:=z) im fmt)))
  rw [test,bind_ok_iff]
  constructor
  · rintro ⟨n,v,parse,rest⟩
    obtain ⟨shape,num,rfl⟩ := (FillIntentRows.decoded im size).mp parse
    obtain ⟨yes,last⟩ := (run shape n num).mp rest
    exact ⟨⟨shape,yes⟩,last⟩
  · rintro ⟨⟨shape,good⟩,same⟩
    have hi := shape.1
    have num : (UInt64.ofNat (count msg)).toNat = count msg := by
      have fit := im.fits
      rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
    exact ⟨_,s,(FillIntentRows.decoded im size).mpr ⟨shape,num,rfl⟩,
      (run shape _ num).mpr ⟨good,same⟩⟩

end Program.FillCheckRule
