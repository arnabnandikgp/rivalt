import BankStable
import BankWidth

namespace Program.BankTripleReceipt
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire OwnerAdmission OwnerEntry
variable {s t : SvmState} {p len : Ptr} {a b d : SerializedAccSpec}
    {r : Runtime} {xs : List SerializedAccSpec} {i : Nat}

open BankTriple BankWidth
variable {x y : Raw} {es : List Bytes}

theorem rawAfter {q : Ptr} (fixed : Fixed (raw s q a) x)
    (im : BytesAt t (AccountView.dataPtr q) x.data) : raw t q a = x := by
  obtain ⟨size,data,rfl⟩ := fixed
  have eq := readback t _ data im
  change data.length = (bytes s (AccountView.dataPtr q) a.dataLen.toNat).length at size
  rw [length] at size
  rw [size] at eq
  exact congrArg (fun xs => {raw s q a with data := xs}) eq

structure Decoded (args : Bytes) (s t : SvmState) (p : Ptr) (a b d : SerializedAccSpec) (len : Ptr)
    (r : Runtime) (es : List Bytes) : Prop where
  stable : BankStable.Preserved s t p a b d len
  host : Membership.dispatch r ⟨s.slot.toNat,s.unixTimestamp.toBitVec.toInt⟩ args
    [owner s p a b d,margin s p a b d,target s p a b d] =
      some ([owner t p a b d,margin t p a b d,target t p a b d],es)
  trace : OwnerEvents.traceOf t = OwnerEvents.traceOf (OwnerTriple.logged s es)
  book : OwnerBook.Preserved [owner s p a b d,margin s p a b d,target s p a b d]
    [owner t p a b d,margin t p a b d,target t p a b d]

abbrev Receipt (s t : SvmState) (p : Ptr) (a b d : SerializedAccSpec) (len : Ptr)
    (r : Runtime) (es : List Bytes) :=
  Decoded (message s p [a,b,d] len) s t p a b d len r es

variable (h : Input s p a b d len r)
include h

theorem frame (left : Fixed (margin s p a b d) x) (right : Fixed (target s p a b d) y)
    (eff : OwnerTriple.Effects s t (parent p [a,b,d]) (OwnerThree.second p [a,b,d]) x y es) :
    BankStable.Preserved s t p a b d len ∧ margin t p a b d = x ∧ target t p a b d = y := by
  have size1 := left.1.trans (view h).first.size
  have size2 : y.data.length = d.dataLen.toNat := right.1.trans (length ..)
  exact ⟨BankStable.stable h (BankRegions.regions h eff size1 size2),
    rawAfter left eff.first,rawAfter right eff.second⟩

theorem project {args : Bytes} (agree : OwnerTriple.Agrees s p [a,b,d] r
    ⟨s.slot.toNat,s.unixTimestamp.toBitVec.toInt⟩ (owner s p a b d) (margin s p a b d)
    (target s p a b d) args) (op : Owner.entry p s = .ok () t) :
    ∃ events, Decoded args s t p a b d len r events := by
  obtain ⟨u,v,events,rule,eff,book⟩ := agree.2 t op
  obtain ⟨first,second⟩ := BankWidth.outputs rule
  obtain ⟨post,left,right⟩ := frame h first second eff
  refine ⟨events,post,?_,eff.trace,?_⟩
  · rw [post.owner,left,right]
    exact (OwnerContract.dispatch_iff ..).mpr rule
  · rw [post.owner,left,right]
    exact book

theorem committed (agree : BankLinked.Agrees s p a b d len r) (op : Owner.entry p s = .ok () t) :
    ∃ events, Receipt s t p a b d len r events := project h agree op

theorem accepted (agree : BankLinked.Agrees s p a b d len r) :
    (∃ out, Membership.dispatch r ⟨s.slot.toNat,s.unixTimestamp.toBitVec.toInt⟩ (message s p [a,b,d] len)
      [owner s p a b d,margin s p a b d,target s p a b d] = some out) ↔
    ∃ post events, Owner.entry p s = .ok () post ∧ Receipt s post p a b d len r events := by
  constructor
  · rintro ⟨out,host⟩
    obtain ⟨post,ok⟩ := agree.1.mpr ⟨out,(OwnerContract.dispatch_iff ..).mp host⟩
    obtain ⟨events,receipt⟩ := committed h agree ok
    exact ⟨post,events,ok,receipt⟩
  · rintro ⟨_,_,_,receipt⟩
    exact ⟨_,receipt.host⟩

end Program.BankTripleReceipt
