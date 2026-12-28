import OwnerGrant

/-! Both directions of the decision without assuming authorization.
Exact application error codes require canonical account inputs. -/
namespace Program.OwnerPairSpec
open LeanSVM LeanSVM.Verify Venue CashAccounts CashWire Wire
open OwnerPair OwnerEntry OwnerRetire

theorem signed {s post : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    (hv : ValidSerializedInput s p xs len) (two : xs.length = 2)
    (ok : Owner.entry p s = .ok () post) :
    s.mem (accPtr p xs 0) = ABI.nonDupMarker ∧
    s.readU8 (accPtr p xs 0+ABI.accIsSignerOffset) ≠ 0 := by
  have num : Input.numAccounts p s = .ok 2 s := by
    simp only [Input.numAccounts,rawLoadU64,hv.numAccsEq,two]
    rfl
  rw [Owner.entry,bind_ok_iff] at ok
  obtain ⟨n,t,count,rest⟩ := ok
  rw [num] at count
  cases count
  simp only [beq_self_eq_true,ite_true] at rest
  rw [bind_ok_iff] at rest
  obtain ⟨args,t,parse,afterParse⟩ := rest
  rw [hv.parse2_valid (by omega)] at parse
  cases parse
  simp only at afterParse
  obtain ⟨⟨⟩,u,owner,afterOwner⟩ := (bind_ok_iff ..).mp afterParse
  obtain ⟨unique,rfl⟩ := (requireNonDup_ok_iff ..).mp owner
  obtain ⟨⟨⟩,_,signer,_⟩ := (bind_ok_iff ..).mp afterOwner
  exact ⟨unique,((requireSigner_ok_iff ..).mp signer).1⟩

theorem initialized {s post : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {o m : Raw} {data : Bytes} (link : Linked s p xs r o m len data)
    (ok : Owner.entry p s = .ok () post) : Initialized r o m := by
  obtain ⟨owner,signer⟩ := signed link.serialized link.count ok
  rw [route link.serialized link.count owner signer] at ok
  split at ok
  · contradiction
  next _ t active =>
    obtain ⟨auth,addr,live⟩ := (marginCheck ..).mp active
    obtain ⟨_,writable,program,_,disc,ownerKey⟩ := auth
    have size := link.size
    have id : AccountImage.KeyAt s (OwnerPair.program p xs len) r.clearing := link.clearing.bytes.data
    have prog : AccountImage.KeyAt s (AccountView.ownerPtr (accPtr p xs 1)) m.account.program :=
      link.ma.program.bytes.data
    have ma := OwnerScratch.keepInput link.margin link.aboveM
      (OwnerScratch.marginFrame s t _ _ _ link.space addr)
    refine ⟨link.signed.mp signer,link.writable.mp writable,(AccountImage.keyEq prog id).mp program,
      (AccountImage.tagEq link.margin (by omega) 0x30a1c450c38e1198).mp disc,
      (AccountImage.keyEq (AccountImage.asKey link.margin 42 (by omega)) link.key).mp ownerKey,?_,
      ((OwnerAdmission.live ma link.size).mp live).2.2⟩
    rw [link.address]
    exact (Address.marginCheck _ _ _ _ _ link.ma.address link.space).mp ⟨t,addr⟩

theorem host {r : Runtime} {o m : Raw} {data : Bytes} {now : RiskWire.Clock}
    (ok : (Membership.dispatch r now data [o,m]).isSome = true) : Initialized r o m := by
  unfold Membership.dispatch at ok
  split at ok
  · contradiction
  have active : Venue.Owner.margin r o m = true := by
    by_cases yes : Venue.Owner.margin r o m = true
    · exact yes
    simp [Venue.Owner.dispatch,yes,guard,Alternative.failure] at ok
  obtain ⟨sig,w,prog,_,tag,_,_,count,owner,key⟩ := (OwnerContract.active_iff ..).mp active
  exact ⟨sig,w,prog,tag,owner,key,count⟩

def Agrees (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (r : Runtime)
    (now : RiskWire.Clock) (o m : Raw) (data : Bytes) : Prop :=
  (GovernProof.Success (Owner.entry p s) ↔ ∃ z, OwnerContract.Contract r now data [o,m] z) ∧
  ∀ post, Owner.entry p s = .ok () post →
    ∃ out, OwnerContract.Contract r now data [o,m] ([o,out],[]) ∧
      OwnerOutput.Effects s post (parent p xs) out ∧ OwnerBook.Preserved [o,m] [o,out]

theorem decisions {s : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {o m : Raw} {data : Bytes} {now : RiskWire.Clock}
    (link : Linked s p xs r o m len data)
    (canonical : Initialized r o m → Matches s p xs r now o m data (Owner.entry p s)) :
    Agrees s p xs r now o m data := by
  have accepted (post : SvmState) (ok : Owner.entry p s = .ok () post) :
      ∃ out, OwnerContract.Contract r now data [o,m] ([o,out],[]) ∧
        OwnerOutput.Effects s post (parent p xs) out ∧ OwnerBook.Preserved [o,m] [o,out] := by
    have actual := canonical (initialized link ok)
    rw [ok] at actual
    obtain ⟨out,rcpt,eff,same⟩ := actual.2.2
    exact ⟨out,(OwnerContract.committed ..).mp rcpt,eff,same⟩
  refine ⟨⟨?_,?_⟩,accepted⟩
  · rintro ⟨post,ok⟩
    obtain ⟨out,rule,_⟩ := accepted post ok
    exact ⟨_,rule⟩
  · rintro ⟨z,h⟩
    have call := (OwnerContract.dispatch_iff ..).mpr h
    have actual := canonical (host (by rw [call]; rfl))
    cases step : Owner.entry p s with
    | ok val post => exact ⟨post,by cases val; rfl⟩
    | err code scratch =>
      rw [step] at actual
      have failed := actual.2.2.1
      have denied := (OwnerContract.refused ..).mp failed
      exact False.elim (denied ⟨z,h⟩)

theorem retirement {s : SvmState} {p : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {o m : Raw} (link : Linked s p xs r o m 8 closeTag) (now : RiskWire.Clock) :
    Agrees s p xs r now o m closeTag :=
  decisions link (fun init => OwnerRetire.agrees link init now)

theorem delegation {s : SvmState} {p : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {o m : Raw} {data : Bytes} {now : RiskWire.Clock}
    (link : Linked s p xs r o m 49 data) (request : data.take 8 = OwnerGrant.tag)
    (apart : (parent p xs).toNat+1698 ≤ (message p xs).toNat)
    (aligned : OwnerClock.Aligned s) (clock : s.unixTimestamp.toBitVec.toInt = now.time) :
    Agrees s p xs r now o m data :=
  decisions link (fun init => OwnerGrant.agrees link init request apart aligned clock)

end Program.OwnerPairSpec
