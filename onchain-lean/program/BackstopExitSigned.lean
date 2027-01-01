import BackstopExitEffect
import BackstopExitExtra

namespace Program.BackstopExitSigned
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open AccountView (keyPtr dataPtr)
variable {s t u v w : SvmState} {p len pid ix tag size : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row}
open BackstopExitRule
variable {f : Fixed}
open BackstopExitHeader (Slots slots Images)
open StartInput (Input)
variable {q : Slots}
open BankWire (message)
open BackstopExitRoute (call finish)
open BackstopExitEffect (Written Ready)
open BackstopExitAuthority (Responses)
open GovernProof (Success)
open CollectSequence (bind)

/-- Only the two reached PDA responses, the runtime timestamp and the
serialized bank layout are external. The selector, flags, owners, aliases,
widths, constraints, clock arithmetic and sequence are checked in code. -/
structure Bank (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (rt : Runtime) (rows : List Row) : Prop where
  input : Input s p len xs rt rows
  room : 504 ≤ s.stackSp.toNat
  aligned : s.stackSp.toNat % 8 = 0
  clock : s.unixTimestamp.toBitVec.toInt = rt.now
  service : ∀ f tail, rows = Fixed.list f tail → selected (message s p xs len) →
    distinct f = true → header rt f → Responses s (slots p len xs) rt f

theorem prepared (b : Bank s p len xs rt (f.list rest))
    (sel : selected (message s p xs len)) (diff : distinct f = true) (head : header rt f) :
    Ready s (slots p len xs) rt f :=
  ⟨BackstopExitInput.images b.input ((BackstopExitInput.unique b.input).mpr diff),
    head,BackstopExitSpace.layout b.input diff,b.room,b.aligned,b.clock,
    b.service f rest rfl sel diff head⟩

variable (b : Bank s p len xs rt rows)
include b

theorem applied (op : BackstopExit.entry p s = .ok () t) :
    ∃ f, rows = Fixed.list f [] ∧ approved rt (message s p xs len) f ∧
      Written s t (slots p len xs) rt f := by
  have bank := b.input.bank
  have size : 3 ≤ xs.length := by
    apply Classical.byContradiction
    intro bad
    rw [BackstopExitRoute.small bank.wire (Nat.lt_of_not_ge bad)] at op
    contradiction
  rw [BackstopExitRoute.dispatch bank.wire bank.low size] at op
  split at op
  · rename_i sel
    have sz := b.input.count
    match rows with
    | [] | [_] | [_,_] => simp at sz;omega
    | o::m::c::tail =>
      let f : Fixed := ⟨o,m,c⟩
      have input : Input s p len xs rt (f.list tail) := b.input
      rw [call,bind_ok_iff,OwnerContext.one] at op
      obtain ⟨u,headerOk,body⟩ := op
      obtain ⟨diff,head,rfl⟩ := (BackstopExitInput.checked input).mp headerOk
      have ready := prepared (rest:=tail) b sel diff head
      have auth := BackstopExitAuthority.checked ready.im head ready.service
        (Nat.le_trans (by decide) b.room)
      obtain ⟨⟨⟩,v,permit,final⟩ := (bind_ok_iff ..).mp body
      obtain ⟨three,ok⟩ := BackstopExitExtra.exactCount.mp final
      have reached := BackstopExitEffect.request ready (auth.frame v permit)
      have num := congrArg UInt64.toNat three
      rw [MakerRoute.countEq bank.wire,show (3:Ptr).toNat = 3 by rfl] at num
      have empty : tail = [] := by
        apply List.eq_nil_of_length_eq_zero
        simp only [List.length_cons] at sz;omega
      exact ⟨f,by rw [empty];rfl,⟨sel,diff,head,auth.iff.mp ⟨v,permit⟩,
        reached.1.mp ⟨_,ok⟩⟩,reached.2 _ ok⟩
  · contradiction

theorem complete : Success (BackstopExit.entry p s) ↔
    ∃ out ev, attempt rt (message s p xs len) rows = some (out,ev) := by
  constructor
  · rintro ⟨t,op⟩
    obtain ⟨f,rfl,ok,_⟩ := applied b op
    exact ⟨_,_,requested.mpr ⟨ok,rfl,rfl⟩⟩
  · rintro ⟨out,ev,step⟩
    obtain ⟨f,rfl,⟨sel,diff,head,auth,legal⟩,_,_⟩ := shape step
    have bank := b.input.bank
    have ready := prepared b sel diff head
    have check := BackstopExitAuthority.checked ready.im head ready.service
      (Nat.le_trans (by decide) b.room)
    obtain ⟨v,op⟩ := check.iff.mpr auth
    obtain ⟨t,done⟩ := (BackstopExitEffect.request ready (check.frame v op)).1.mpr legal
    have sz : UInt64.ofNat xs.length = 3 := by rw [←b.input.count];rfl
    rw [BackstopExitRoute.dispatch bank.wire bank.low (BackstopExitInput.many b.input),
      ite_eq_left sel,call,bind ((BackstopExitInput.checked b.input).mpr ⟨diff,head,rfl⟩)]
    exact ⟨t,(bind_ok_iff ..).mpr ⟨(),v,op,BackstopExitExtra.exactCount.mpr ⟨sz,done⟩⟩⟩

theorem refused : attempt rt (message s p xs len) rows = none ↔
    ∃ code st, BackstopExit.entry p s = .err code st ∧
      OwnerReceipt.visible s (BackstopExit.entry p s) = s := by
  constructor
  · intro no
    apply BankShape.rollback
    intro ok
    obtain ⟨_,_,hit⟩ := (complete b).mp ok
    rw [no] at hit;contradiction
  · rintro ⟨_,_,err,_⟩
    cases step : attempt rt (message s p xs len) rows with
    | none => rfl
    | some pair =>
      obtain ⟨_,hit⟩ := (complete b).mpr ⟨pair.1,pair.2,step⟩
      rw [err] at hit;contradiction

end Program.BackstopExitSigned
