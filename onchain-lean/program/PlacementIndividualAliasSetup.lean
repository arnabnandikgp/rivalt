import PlacementIndividualAliasLayout
import PlacementIndividualAliasKept

namespace Program.PlacementIndividualAliasSetup
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open AccountView (keyPtr dataPtr)
open PlacementBankInput (slots rows)
open PlacementBankStep (Ready)
open PlacementBankTail (count)
open PlacementBranchStart (endArgs buffer prepared)
open PlacementBankClock (Read)
open MakerClock (ptr stamp)
open CollectRows (Book)
open AccountImage (KeyAt)
open PlacementIndividualFrame (Layout)
variable {s t u v w z : SvmState} {p len height ctx prior : Ptr}
    {xs : List SerializedAccSpec} {e : Governance.Env} {rt : StartRule.Runtime}
    {dir : RiskWire.Directory} {map : Nat → RiskWire.Keys}
    {k : Key} {bump : UInt8} {n : Nat}

open PlacementIndividualBank (book Located)
open PlacementMarketMove (Room)
open PlacementSeekMask (Original)

open PlacementIndividualSetup (base state allocated)
open PlacementIndividualAliasBase (Base)
open PlacementIndividualAliasWindow (Window)

variable (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : Ready s p xs len height e false)
include h ready

theorem init (rd : Read s t e) (fr : Frame (stamp t) z 96)
    (space : 256 ≤ z.stackSp.toNat) (key : KeyAt z (buffer (stamp t)) k)
    (dir : RiskWire.Directory) (map : Nat → RiskWire.Keys) :
    Base s (state z p len xs (ptr t)) p xs len (book s p len (base z) xs e dir map) 1144 ∧
    KeyAt (state z p len xs (ptr t)) (buffer (stamp t)) k := by
  obtain ⟨_,top⟩ := PlacementIndividualSetup.alloc space
  have lev := fr.level
  rw [rd.level] at lev
  have cap : s.stackSp.toNat ≤ 0x400000000 := h.bank.low
  have dep := rd.frame.level
  rw [rd.level] at dep
  have fixed := PlacementRawEntry.input h ready.1
  have im := PlacementBankInput.images fixed
  have saved := PlacementCrossSetup.stored (allocated z) (accPtr p xs 1)
    (OwnerPair.program p xs len) (accPtr p xs 10) (count xs)
    (ctx:=base z) (clock:=ptr t) (by omega) (by omega) rd.fit
  have afterSetup : Frame z (state z p len xs (ptr t)) 256 :=
    ⟨top,fun j ge => saved.keep j (.inr (by omega)),rfl⟩
  have frame := compose rd.frame (compose fr afterSetup)
  have clear : (state z p len xs (ptr t)).readU64 (base z+32) = 0 := saved.words.unused
  have site : Window s (state z p len xs (ptr t)) p xs len (base z) 1144 := by
    refine ⟨⟨h.bank,frame,ready.1.1,ready.2.1.2.2.2.1,saved.words.number,saved.start,by omega,
      ?_⟩,Nat.le_refl _,by omega⟩
    rw [clear]
    exact PlacementSeekMask.empty _
  refine ⟨⟨site,(after im.ma frame).bytes,im.maSize,
    (PlacementBankInput.slot fixed (i:=7) (by decide)).high⟩,?_⟩
  have level : (buffer (stamp t)).toNat+40 = (stamp t).stackSp.toNat :=
    (PlacementBranchStart.frame (s:=stamp t) (by rw [rd.level];omega)).level
  rw [rd.level] at level
  apply AccountImage.keyFrame key
  intro j bound
  have pos : (buffer (stamp t)+UInt64.ofNat j).toNat = (buffer (stamp t)).toNat+j :=
    u64_add_ofNat_toNat_noWrap (by omega)
  exact afterSetup.keep _ (by omega)

end Program.PlacementIndividualAliasSetup
