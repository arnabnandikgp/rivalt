import PlacementTickPass

namespace Program.PlacementTickWindow
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open AccountView (keyPtr dataPtr)
open PlacementBankInput (slots rows)
open PlacementBankStep (Ready)
open PlacementBankTail (Tail)
open PlacementChosen (cursor Chosen)
open PlacementBranchStart (buffer)
open PlacementContextData (Inputs)
open MakerClock (ptr stamp)
variable {s t u v z : SvmState} {p len height mask i : Ptr} {xs : List SerializedAccSpec}
    {e : Governance.Env} {rt : StartRule.Runtime} {keys : Nat → Key} {k : Key} {b : UInt8}
    {ip : Raw} {used : Nat}

open PlacementPositionRoute (request)
open PlacementBankTail (count)
open PlacementBranchStart (endArgs)
open PlacementContext (base state)
open CollectSequence (bind)
variable {ctx slot now prior : Ptr}

open PlacementBankTail (rest)
open PlacementTickPass (position tick)
open LaneCashLeg (inspect spent)
open PlacementContextView (Known)
open PlacementRequestPass (Stable)
variable {w : SvmState}

structure Window (s w : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (ctx i mask : Ptr) (ip : Raw) : Prop where
  frame : ∃ n, Frame s w n
  room : 96 ≤ w.stackSp.toNat
  low : w.stackSp.toNat ≤ ctx.toNat
  high : ctx.toNat+424 ≤ s.stackSp.toNat
  pid : w.readU64 ctx = OwnerPair.program p xs len
  record : Image w (slots p xs len).exec (rows s p xs).exec
  layout : Image w (slots p xs len).layout (rows s p xs).layout
  selected : Image w (cursor p xs i) ip
  marked : ∃ prior, CollectMask.Tracked mask (rest s p xs) prior ∧ Known (rest s p xs) prior ∧
    CollectView.View w ctx (rest s p xs) (key (rows s p xs).exec 10 :: prior)

theorem window (h : PlacementRawEntry.Runtime s p xs len e) (ready : Ready s p xs len height e true)
    (tail : Tail xs keys) (chosen : Chosen s p xs e i ip)
    (facts : Inputs s t z u p len xs e mask i k b) (room : 1648 ≤ s.stackSp.toNat)
    (fr : Frame u w (spent u (position p xs i))) :
    Window s w p len xs (base z) i mask ip := by
  have lev := facts.frame.level
  have top := fr.level
  have mark : (base z).toNat = u.stackSp.toNat := congrArg UInt64.toNat facts.pointers.stack.symm
  have cap := (PlacementContextData.bounds (BankWire.message s p xs len)).2
  have cost : spent u (position p xs i) ≤ 48 := by
    unfold spent CollectPosition.used
    split <;> decide
  have max := s.stackSp.toNat_lt
  have pid : w.readU64 (base z) = u.readU64 (base z) :=
    MemBytes.readU64_of_mem_eq (by omega) (fun j lo _ => fr.keep j (by omega))
  have keep := compose facts.frame fr
  have im := PlacementBankInput.images (PlacementRawEntry.input h ready.1)
  obtain ⟨prior,tr,keys,view⟩ := facts.marked
  exact ⟨⟨_,keep⟩,by omega,by omega,by omega,pid.trans facts.pointers.program,
    after im.exec keep,after im.layout keep,(PlacementChosen.located h ready tail keep chosen).2,
    prior,tr,keys,CollectView.advance view fr⟩

/-- Only the context and lower scratch may change on the way to posting.
This allowance includes the old member, mask word, and page pointer. -/
structure Below (w v : SvmState) (ctx : Ptr) : Prop where
  stack : v.stackSp.toNat ≤ w.stackSp.toNat
  keep : ∀ j : Ptr, ctx.toNat+424 ≤ j.toNat → v.mem j = w.mem j
  quiet : traceOf v = traceOf w

theorem stable (h : PlacementRawEntry.Runtime s p xs len e) (ready : Ready s p xs len height e true)
    (tail : Tail xs keys) (room : 1648 ≤ s.stackSp.toNat)
    (before : ∀ i ip, Chosen s p xs e i ip →
      PlacementTickEntry.Aligned (rows s p xs).exec (rows s p xs).layout →
      Portfolio.validLeg (Venue.Release.leg ip) = true →
      ∀ w ctx mask, Window s w p len xs ctx i mask ip →
      ∀ v, tick p len xs i ctx w = .ok () v → Below w v ctx) :
    Stable s t p len xs e := by
  intro i ip chosen z mask k b facts
  apply PlacementTickPass.retains h ready tail chosen facts (by omega)
  intro aligned leg w _ fr v ok
  have win := window h ready tail chosen facts room fr
  have post := before i ip chosen aligned leg w (base z) mask win v ok
  obtain ⟨n,prior⟩ := win.frame
  have bound := win.high
  have lower := post.stack
  have top := prior.level
  exact ⟨s.stackSp.toNat-v.stackSp.toNat,by omega,
    fun j ge => (post.keep j (by omega)).trans (prior.keep j ge),post.quiet.trans prior.trace⟩

end Program.PlacementTickWindow
