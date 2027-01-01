import PlacementIndividualSetup

namespace Program.PlacementIndividualInputs
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open AccountView (keyPtr dataPtr)
open PlacementBankInput (slots rows)
open PlacementBankStep (Ready)
open PlacementBankTail (Tail rest count)
open PlacementBranchStart (endArgs buffer prepared)
open PlacementBankClock (Read)
open MakerClock (ptr stamp)
open CollectSequence (bind refused)
open CollectRows (Book)
open AccountImage (KeyAt)
open PlacementIndividualFrame (Layout)
open PlacementIndividualLink (Environment)
open PlacementIndividualCallback (Input)
variable {s t u v w z : SvmState} {p len height ctx prior : Ptr}
    {xs : List SerializedAccSpec} {e : Governance.Env} {rt : StartRule.Runtime}
    {keys : Nat → Key} {dir : RiskWire.Directory} {map : Nat → RiskWire.Keys}
    {k : Key} {bump : UInt8} {n : Nat}

open PlacementIndividualBank (book Located)
open PlacementLegacyFind (answer)
variable {aux : Ptr}

open PlacementIndividualImages (Images seeds)
open PlacementCrossSetup (Inputs staged)
open PlacementIndividualBank (table)
open CollectTable (input)

open PlacementIndividualSetup (base allocated state initial)
open PlacementIndividualLink (selected)
open PlacementCrossPrefix (Built)
open PlacementCrossVisit (ordinal)

def Mapping (a : Book) (market : Raw) (s : SvmState) :=
  ∀ i < PlaceIndex.count a.m, i < 16 → selected a market ≠ ordinal i →
    ∀ v, Built a (selected a market) s i v → PlacementCrossSnapshot.Mapped a v i

structure Prepared (s t z : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (e : Governance.Env) (rt : StartRule.Runtime) (dir : RiskWire.Directory)
    (map : Nat → RiskWire.Keys) (bump : UInt8) : Prop where
  env : Environment (state z p len xs (ptr t)) (book s p len (base z) xs e dir map)
    (rows s p xs).market
  images : Images s (state z p len xs (ptr t)) p len (buffer (stamp t)) xs rt bump
  layout : Located s p len (base z) xs e dir map
  clock : ObserveTime.Values (state z p len xs (ptr t)) (ptr t) e.clock
  frame : Frame s (state z p len xs (ptr t)) 1144

variable (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : Ready s p xs len height e false) (tail : Tail xs keys)
include h ready tail

theorem readyAt (rd : Read s t e) (fr : Frame (stamp t) z 96)
    (room : 4984 ≤ s.stackSp.toNat) (key : KeyAt z (buffer (stamp t)) k)
    (byte : z.readU8 (buffer (stamp t)+32) = bump)
    (found : rt.find (seeds s p xs) = some (k,bump))
    (svc : Mapping (book s p len (base z) xs e dir map) (rows s p xs).market
      (state z p len xs (ptr t))) :
    Prepared s t z p len xs e rt dir map bump := by
  have top := rd.frame.level
  have start := fr.level
  have space : 256 ≤ z.stackSp.toNat := by omega
  have cap : s.stackSp.toNat ≤ 0x400000000 := h.bank.low
  have init := initial h ready tail rd fr space dir map
  obtain ⟨w,op,site,zero,stack,trace,keep⟩ := PlacementCrossSetup.run init
  rw [PlacementCrossSetup.initialized] at op
  cases op
  have offset := (PlacementIndividualSetup.alloc space).2
  have later : Frame z (state z p len xs (ptr t)) 256 := by
    refine ⟨offset,?_,trace⟩
    intro j ge
    exact keep j (.inr (by change (base z).toNat+160 ≤ j.toNat;omega))
  have next := compose fr later
  have all := compose rd.frame next
  have buf : (buffer (stamp t)).toNat+40 = (stamp t).stackSp.toNat :=
    (PlacementBranchStart.frame (by omega : 40 ≤ (stamp t).stackSp.toNat)).level
  have max := (stamp t).stackSp.toNat_lt
  obtain ⟨addr,_⟩ := PlacementContextData.preserve later (by omega) (by omega) key byte
  have layout := PlacementIndividualBank.layout h ready tail (base z) dir map
  have limit : (dataPtr (slots p xs len).ma).toNat+1698 ≤ (OwnerPair.message p xs).toNat :=
    layout.message
  have high := (OwnerPair.message p xs).toNat_lt
  refine ⟨⟨site,zero,init.high,⟨init.above,?_⟩,?_,svc⟩,
    PlacementIndividualImages.images h ready all addr found,layout,?_,all⟩
  · change (dataPtr (slots p xs len).ma).toNat+154+96*16+8 < 2^64
    omega
  · have lev := all.level
    omega
  · exact rd.value.preserved rd.fit (fun j lo _ => next.keep j (by rw [rd.level];exact lo))

end Program.PlacementIndividualInputs
