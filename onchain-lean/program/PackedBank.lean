import PackedRoute

namespace Program.PackedBank
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open PackedPlan (selected header distinct called)
open OwnerPair (program)
open BankWire (message)
open StartInput (Input)
open PackedSeeds (args)
open PackedSpace (layout)
open PackedInput (many slots)
open PackedCover (Common)
open PackedPayment (eligible)
open PackedEffect (Ready)
open PackedRoute (headers call)
variable {s t u : SvmState} {p : Ptr} {a b c d sys : Row} {k : Key} {env : Governance.Env}
    {rt : StartRule.Runtime} {rows tail : List Row} {xs : List SerializedAccSpec} {len : Ptr}
    {h : Ptr}

structure Bank (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (env : Governance.Env)
    (rt : StartRule.Runtime) (rows : List Row) : Prop where
  input : Input s p len xs rt rows
  common : Common rows
  service : ∀ a b c d sys tail, rows = a::b::c::d::sys::tail → selected (message s p xs len) →
    distinct a b c d sys → header rt a b c →
    PackedService.Runtime s (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2) (accPtr p xs 3)
      (accPtr p xs 4) (accPtr p xs 5) (program p xs len) (OwnerPair.message p xs)
      env rt (message s p xs len) a b c d sys tail

def Tried (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (rows : List Row) :=
  5 ≤ xs.length ∧ selected (message s p xs len) ∧ headers p len xs s = .ok () s ∧
    ∃ a b c d sys tail, rows = a::b::c::d::sys::tail ∧
      ProducerStage.Tried s (args s (accPtr p xs 1) (accPtr p xs 2) (OwnerPair.message p xs))
        (accPtr p xs 0) (accPtr p xs 3) (accPtr p xs 4) (program p xs len) 4 6349 d.raw

theorem prepared (q : Bank s p len xs env rt (a::b::c::d::sys::tail))
    (sel : selected (message s p xs len)) (diff : distinct a b c d sys) (head : header rt a b c) :
    Ready s (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2) (accPtr p xs 3) (accPtr p xs 4)
      (program p xs len) (OwnerPair.message p xs) (UInt64.ofNat xs.length)
      env rt (message s p xs len) a b c d sys tail := by
  have svc := q.service _ _ _ _ _ _ rfl sel diff head
  have im := slots q.input diff
  have room : 160 ≤ s.stackSp.toNat := Nat.le_trans (by decide) q.input.bank.room
  have place := layout q.input diff
  have data := (BankLayout.instruction q.input.bank.wire q.input.bank.low).2.1
  have pay := PackedService.payment svc im head sel room diff
  refine ⟨pay,?_⟩
  intro t k op
  have fr := (eligible.mp ((PackedPayment.funded pay).mp ⟨_,op⟩).1).2.2.2.1
  obtain ⟨call,context,src,above,remain⟩ :=
    PackedService.afterCall svc im head sel room diff place data op
  refine ⟨call,context,src,above,?_⟩
  intro u auth f
  obtain ⟨view,lookup⟩ := remain _ auth f
  exact PackedCover.checked q.input q.common diff head fr
    (PackedSpace.suffix place q.input.bank.low call f) view lookup

theorem reached (q : Bank s p len xs env rt rows) :
    Tried s p len xs rows ↔ called rt (message s p xs len) rows = true := by
  constructor
  · rintro ⟨_,sel,h,a,b,c,d,sys,tail,rfl,tried⟩
    obtain ⟨diff,head,_⟩ := (PackedInput.check q.input).mp h
    exact (PackedPayment.reached (prepared q sel diff head).payment tail).mp tried
  · intro ok
    match rows with
    | [] | [_] | [_,_] | [_,_,_] | [_,_,_,_] => simp [called] at ok
    | a::b::c::d::sys::tail =>
      obtain ⟨k,req⟩ := Option.isSome_iff_exists.mp ok
      obtain ⟨sel,diff,head,_⟩ := eligible.mp req
      exact ⟨many q.input,sel,(PackedInput.check q.input).mpr ⟨diff,head,rfl⟩,
        a,b,c,d,sys,tail,rfl,(PackedPayment.reached (prepared q sel diff head).payment tail).mpr ok⟩

end Program.PackedBank
