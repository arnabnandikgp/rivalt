import BankReleaseTable

namespace Program.BankReleaseAdmission
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open GovernCheck BankReleaseWire
variable {e : Governance.Env} {b : ReleaseRoute.Slots}

open BankReleaseTable
variable {a : Accounts}

def Eligible (e : Governance.Env) (a : Accounts) :=
  a.owner.signer ∧ Governance.domain e a.domain ∧ BankReleaseMargin.Active e a.owner a.margin ∧
  key a.margin 10 = a.domain.account.key ∧ BankReleasePosition.Active e a.margin a.pos ∧
  BankReleaseRisk.rule e a.domain a.pos a.risk a.exec ∧ BankReleaseLedger.Valid e a.domain a.ledger

theorem checked (im : BankReleaseTable.Images s b e a) (ans : Answers s b e a)
    (room : 600 ≤ s.stackSp.toNat) :
    Spec s (ReleaseRoute.inspect b s) 600 (Eligible e a) := by
  have step := CreateMargin.checked (e := e) ⟨im.domain,im.ds,im.id,by omega,ans.domain⟩
  have nondup (t : SvmState) : requireNonDup b.owner Err.invalidAccountData s = .ok () t ↔
      True ∧ t = s := by simp [requireNonDup_ok_iff,im.owner.marker]
  have signer (t : SvmState) : requireSigner b.owner Err.missingRequiredSignature s = .ok () t ↔
      a.owner.signer = true ∧ t = s := by rw [requireSigner_ok_iff,im.signer]
  rw [ReleaseRoute.inspect,Eligible,← true_and (a.owner.signer = true ∧ _)]
  apply before nondup
  apply before signer
  refine combine (b := 512) step ?_
  intro t d f
  refine combine (b := 408) (BankReleaseMargin.checked (after im.margin f) im.ms (keyAfter im.id f)
    (keyAfter im.owner.address f) (by have := f.level;omega) (ans.margin t d)) ?_
  intro u m g
  have dm := compose f g
  have domain := keyAfter im.domain.info.address dm
  have margin := after im.margin dm
  have bound (v : SvmState) :
      requireKeyEq (AccountView.dataPtr b.margin+10) (AccountView.keyPtr b.d) Err.invalidAccountData u =
        .ok () v ↔ key a.margin 10 = a.domain.account.key ∧ v = u := by
    rw [requireKeyEq_ok_iff]
    exact and_congr (linked margin domain 10 (by have := im.ms;omega)) Iff.rfl
  apply before bound
  refine combine (b := 288) (BankReleasePosition.checked (after im.pos dm) im.ps margin im.ms
    (keyAfter im.id dm) (by have := dm.level;omega) (ans.pos t d u m)) ?_
  intro v ip h
  have pre := compose dm h
  obtain ⟨layout,record,cash⟩ := ans.records t d u m v ip
  refine combine (b := 104) (BankReleaseRisk.checked (after im.exec pre) (after im.pos pre)
    (after im.risk pre) (keyAfter im.domain.info.address pre) (keyAfter im.id pre)
    im.es im.ps im.rs (by have := pre.level;omega) layout record) ?_
  intro w r k
  have all := compose pre k
  exact BankReleaseLedger.checked (after im.ledger all) im.ls (keyAfter im.domain.info.address all)
    (keyAfter im.id all) (by have := all.level;omega) (cash w r)

end Program.BankReleaseAdmission
