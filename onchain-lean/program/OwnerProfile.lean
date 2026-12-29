import OwnerReceipt
import Venue.AttachmentRisk

/-! Derive the canonical entry premises from the typed original images.
No successful call of the margin or market address routine is assumed.
The linkage still requires accurate runtime metadata and address results. -/
namespace Program.OwnerProfile
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire
open OwnerAdmission OwnerErrors AttachmentRisk

structure Initialized (r : Runtime) (o m a : Raw) : Prop where
  signed : o.signer = true
  writable : m.account.writable = true
  marginProgram : m.account.program = r.clearing
  marginTag : m.data.take 8 = [152,17,142,195,80,196,161,48]
  owner : key m 42 = o.account.key
  margin : r.derive (parentSeed o m) (byte m 9) = some m.account.key
  count : read m.data 150 4 ≤ 16
  marketProgram : a.account.program = r.clearing
  marketTag : a.data.take 8 = [219,190,213,55,0,227,198,154]
  market : r.derive (.market (target a)) (byte a 9) = some a.account.key

theorem prepare {s : SvmState} {p : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {o m a : Raw} (link : Linked s p xs r o m a)
    (init : Initialized r o m a) : ∃ t u, Canonical s t u p xs := by
  have space := link.space
  have addr := (Address.marginCheck s (signer p xs) (acc p xs) (pid s p xs) _
    link.ma.address (by omega)).mpr (link.marginResult.symm.trans init.margin)
  obtain ⟨t,margin⟩ := addr
  have frame := OwnerScratch.marginFrame s t _ _ _ (by omega) margin
  have offset : t.stackSp.toNat + 104 = s.stackSp.toNat := by
    rw [frame.sp,u64_sub_toNat_noWrap (by change 104 ≤ _; omega),
      show (104:UInt64).toNat = 104 by rfl]; omega
  have le : t.stackSp.toNat ≤ s.stackSp.toNat := by omega
  have terms := OwnerScratch.keepInput link.market link.aboveA frame
  have ma := OwnerScratch.keepInput link.margin link.aboveM frame
  have listed := metaAfter link.termsMeta frame le
  have hdr := header listed (storedAfter link.program frame le) terms link.terms
  have market := (Address.marketCheck t (marketAcc p xs) (pid s p xs) _
    listed.address (by omega)).mpr ((link.marketResult t margin).symm.trans init.market)
  obtain ⟨u,listedKey⟩ := market
  refine ⟨t,u,link.signed.mpr init.signed,(authorized link).mpr
    ⟨init.writable,init.marginProgram,init.marginTag,init.owner⟩,margin,?_,
    hdr.mpr ⟨init.marketProgram,init.marketTag⟩,listedKey⟩
  have count : (t.readU32 (OwnerEntry.parent p xs+150)).toNat = read m.data 150 4 :=
    OwnerImage.read32 ma 150 (by rw [link.size]; decide)
  rw [UInt32.le_iff_toNat_le,count]
  exact init.count

theorem receipt {s : SvmState} {p : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {o m a : Raw} (link : Linked s p xs r o m a)
    (init : Initialized r o m a) (now : RiskWire.Clock) :
    OwnerReceipt.Matches s p xs r now o m a (Owner.entry p s) := by
  obtain ⟨t,u,base⟩ := prepare link init
  exact OwnerReceipt.agrees link base now

theorem financial {s post : SvmState} {p : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {o m a : Raw} (link : Linked s p xs r o m a)
    (ok : Owner.entry p s = .ok () post) :
    ∃ out, OwnerOutput.Effects s post (OwnerEntry.parent p xs) out ∧
      ∀ book : Book,
      Portfolio.capacity (word out 83).toNat (word out 91).toNat (rows book out) =
        Portfolio.capacity (word m 83).toNat (word m 91).toNat (rows book m) ∧
      ∀ mid, total book out mid lots = total book m mid lots ∧
        total book out mid marked = total book m mid marked ∧
        total book out mid contribution = total book m mid contribution := by
  obtain ⟨out,spec,frame⟩ := acceptedImage link ok
  exact ⟨out,frame,fun book => unchanged book link.sorted spec⟩

end Program.OwnerProfile
