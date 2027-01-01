import PlacementIndividualImages
import PlacementSiteBank

namespace Program.PlacementIndividualSetup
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

def base (z : SvmState) := z.stackSp-256
def allocated (z : SvmState) := {z with stackSp := base z}

theorem alloc (room : 256 ≤ z.stackSp.toNat) :
    Frame z (allocated z) 256 ∧ (base z).toNat+256 = z.stackSp.toNat := by
  have top : (base z).toNat+256 = z.stackSp.toNat := by
    rw [base,u64_sub_toNat_noWrap (by exact room),show (256:Ptr).toNat = 256 by rfl];omega
  exact ⟨⟨top,fun _ _ => rfl,rfl⟩,top⟩

def state (z : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (clock : Ptr) :=
  staged (allocated z) (base z) (accPtr p xs 1) (OwnerPair.program p xs len)
    (accPtr p xs 10) (count xs) clock

variable (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : Ready s p xs len height e false) (tail : Tail xs keys)
include h ready tail

theorem initial (rd : Read s t e) (fr : Frame (stamp t) z 96)
    (space : 256 ≤ z.stackSp.toNat) (dir : RiskWire.Directory) (map : Nat → RiskWire.Keys) :
    Inputs (allocated z) (book s p len (base z) xs e dir map)
      (accPtr p xs 1) (OwnerPair.program p xs len) (accPtr p xs 10) (count xs) (ptr t) := by
  obtain ⟨stack,top⟩ := alloc space
  have lev := fr.level
  rw [rd.level] at lev
  have before := compose fr stack
  have all := compose rd.frame before
  have cap : s.stackSp.toNat ≤ 0x400000000 := h.bank.low
  have dep := rd.frame.level
  rw [rd.level] at dep
  have fixed := PlacementRawEntry.input h ready.1
  have im := PlacementBankInput.images fixed
  have atDom := (BankTable.bound (table h ready tail) fixed.dom.index)
  have ge : 0x400000000 ≤ (accPtr p xs 1).toNat := atDom.base
  have dom : Address.Stored (input (allocated z)) (keyPtr (accPtr p xs 1))
      (rows s p xs).dom.account.key := by
    refine ⟨?_,FundEvent.move (keyAfter im.dom.info.address all).bytes (fun _ _ _ => rfl)⟩
    change 0x400000000 ≤ _
    rw [atDom.key];omega
  have clock := rd.value.preserved rd.fit (t:=allocated z)
    (fun j lo _ => before.keep j (by rw [rd.level];exact lo))
  exact ⟨PlacementSiteBank.receiver h all,dom,clock,(after im.ma all).bytes,im.maSize,
    (BankTable.slot (table h ready tail) fixed.ma.index).high,PlacementBankTail.table ready tail h all,
    PlacementBankTail.size ready h,PlacementBankTail.limit ready,
    PlacementBankTail.unique ready tail,Nat.le_refl _,by change (base z).toNat+256 ≤ _;omega,
    by change (base z).toNat+256 ≤ _;omega,rd.fit⟩

end Program.PlacementIndividualSetup
