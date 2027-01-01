import BackstopReleaseClock
import BackstopReleaseReceipt

namespace Program.BackstopReleasePrepare
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open AccountView (keyPtr dataPtr)
variable {s t u v w : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row}
open Governance (asBytes field)
open LaneEndRule (State settle room)
open LaneEndWitness (Extra)
open BackstopReleaseRule
variable {f : Fixed} {z : Extra} {y : State} {slot : UInt64}
open BackstopReleaseRoute
open StartInput (Input)
open BankTable (descriptor)
open GovernInput (Frame)
variable {q : Slots} {i count used : Nat}

open BackstopReleaseHeader (Images Original many images)
open BankWire (message)
open GovernInput (compose)
open GovernCheck (Spec)
open BackstopReleaseAddress (Responses)

structure Bank (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (rt : Runtime) (rows : List Row) : Prop where
  input : Input s p len xs rt rows
  space : 584 < s.stackSp.toNat
  aligned : s.stackSp.toNat % 8 = 0
  time : s.unixTimestamp.toBitVec.toInt = rt.now
  service : ∀ f tail, rows = Fixed.list f tail → selected (message s p xs len) →
    Original xs → header rt f → Responses s (slots p len xs) rt f

theorem countOf (h : Input s p len xs rt (f.list rest)) : (remaining xs).toNat = rest.length := by
  have num := many h
  have sz := h.count
  simp only [Fixed.list,List.length_cons] at sz
  rw [remaining,UInt64.toNat_sub_of_le,MakerRoute.countEq h.bank.wire,show (6:Ptr).toNat = 6 by rfl]
  · omega
  · rw [UInt64.le_iff_toNat_le,MakerRoute.countEq h.bank.wire]
    exact num

theorem sizeOfInput (h : Input s p len xs rt (f.list rest)) : 6+(remaining xs).toNat = xs.length := by
  have sz := h.count
  simp only [Fixed.list,List.length_cons] at sz
  rw [countOf h]
  omega

variable (b : Bank s p len xs rt (f.list rest)) (sel : selected (message s p xs len))
include b sel

theorem checked (op : prepare (slots p len xs) (remaining xs) s = .ok () t) :
    approved rt (message s p xs len) f rest ∧ Frame s t 584 := by
  obtain ⟨⟨⟩,_,h,body⟩ := (bind_ok_iff ..).mp op
  have orig := BackstopReleaseHeader.original b.input h
  have im := images b.input orig
  obtain ⟨head,rfl⟩ := (BackstopReleaseHeader.checked im).mp h
  have step := BackstopReleaseAuthority.checked im head (b.service f rest rfl sel orig head)
    (Nat.le_trans (by decide) (Nat.le_of_lt b.space))
  obtain ⟨⟨⟩,u,authOk,more⟩ := (bind_ok_iff ..).mp body
  have fr := step.frame _ authOk
  obtain ⟨⟨⟩,_,rowsOk,extra⟩ := (bind_ok_iff ..).mp more
  obtain ⟨lim,rfl⟩ := (require_ok_iff ..).mp rowsOk
  have width : rest.length ≤ 64 := by
    rw [←countOf b.input]
    exact UInt64.le_iff_toNat_le.mp (of_decide_eq_true lim)
  obtain ⟨⟨⟩,v,found,clock⟩ := (bind_ok_iff ..).mp extra
  obtain ⟨fresh,rfl⟩ := (BackstopReleaseOriginal.checked b.input.bank fr
    (i:=5) (n:=remaining xs) (sizeOfInput b.input) rfl).mp found
  have all : BankOriginal.Unique xs := fun j hi =>
    if lt : j < 6 then orig _ lt else fresh _ (by omega) hi
  have done := BackstopReleaseClock.held im head b.space b.aligned b.time fr
  exact ⟨⟨sel,(BackstopReleaseOriginal.unique b.input).mp all,head,step.iff.mp ⟨_,authOk⟩,
    width,done.iff.mp ⟨_,clock⟩⟩,compose fr (done.frame _ clock)⟩

theorem passed (ok : approved rt (message s p xs len) f rest) :
    ∃ t, prepare (slots p len xs) (remaining xs) s = .ok () t ∧ Frame s t 584 := by
  obtain ⟨_,diff,head,authority,width,ready⟩ := ok
  have all := (BackstopReleaseOriginal.unique b.input).mpr diff
  have orig : Original xs := fun i lt => all _ (Nat.lt_of_lt_of_le lt (many b.input))
  have im := images b.input orig
  have step := BackstopReleaseAuthority.checked im head (b.service f rest rfl sel orig head)
    (Nat.le_trans (by decide) (Nat.le_of_lt b.space))
  obtain ⟨u,key⟩ := step.iff.mpr authority
  have fr := step.frame _ key
  have done := BackstopReleaseClock.held im head b.space b.aligned b.time fr
  obtain ⟨t,time⟩ := done.iff.mpr ready
  have under : remaining xs ≤ 64 := UInt64.le_iff_toNat_le.mpr (by rw [countOf b.input];exact width)
  refine ⟨t,?_,compose fr (done.frame _ time)⟩
  refine (bind_ok_iff ..).mpr ⟨(),s,(BackstopReleaseHeader.checked im).mpr ⟨head,rfl⟩,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),u,key,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),u,(require_ok_iff ..).mpr ⟨decide_eq_true under,rfl⟩,?_⟩
  exact (bind_ok_iff ..).mpr ⟨(),u,(BackstopReleaseOriginal.checked b.input.bank fr
    (i:=5) (n:=remaining xs) (sizeOfInput b.input) rfl).mpr ⟨fun j _ hi => all j hi,rfl⟩,time⟩

end Program.BackstopReleasePrepare
