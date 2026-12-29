import OwnerContext

/-! From the serialized three-account input to the cross-attachment
subroutine, with the signed selector held fixed. -/
namespace Program.OwnerEntry
open LeanSVM LeanSVM.Verify Venue Program.Owner

abbrev tag : UInt64 := 0x5a17523f48bfdf74

/-- The receiver follows the full signed input, including any ignored suffix. -/
abbrev wireLength (s : SvmState) (input : Ptr) (specs : List SerializedAccSpec) :=
  s.readU64 (afterAccsPtr input specs)

theorem entryStep {s : SvmState} {input : Ptr} {specs : List SerializedAccSpec}
    (hv : ValidSerializedInput s input specs (wireLength s input specs))
    (sizeIx : 8 ≤ wireLength s input specs) (len : specs.length = 3)
    (ix : s.readU64 (afterAccsPtr input specs + 8) = tag)
    (owner : s.mem (accPtr input specs 0) = ABI.nonDupMarker)
    (signer : s.readU8 (accPtr input specs 0 + ABI.accIsSignerOffset) ≠ 0) :
    Owner.entry input s =
      let m := accPtr input specs 1
      let pid := afterAccsPtr input specs + 8 + wireLength s input specs
      match Owner.requireMargin (accPtr input specs 0) m pid 6006 s with
      | .err code u => .err code u
      | .ok _ u => Owner.attach (AccountView.dataPtr m) (accPtr input specs 2) pid u := by
  have num : Input.numAccounts input s = .ok 3 s := by
    simp only [Input.numAccounts,rawLoadU64,hv.numAccsEq,len]
    rfl
  have parse := hv.parse3_valid (by omega)
  have unique := (requireNonDup_ok_iff _ Err.invalidAccountData s s).mpr ⟨owner,rfl⟩
  have auth := (requireSigner_ok_iff _ Err.missingRequiredSignature s s).mpr ⟨signer,rfl⟩
  have ok : ∀ t, Owner.check true t = .ok () t := fun _ => rfl
  simp only [Owner.entry,Bind.bind,SolanaM.bind,num,
    show ((3 : UInt64) == 2) = false by decide,beq_self_eq_true,
    Bool.false_eq_true,ite_false,ite_true,ok,parse,unique,auth,
    decide_eq_true sizeIx,loadU64,rawLoadU64,
    UInt64.add_zero,ix,show (tag == 0x286f73997f1625a5) = false by decide]
  cases Owner.requireMargin (accPtr input specs 0) (accPtr input specs 1)
    (afterAccsPtr input specs + 8 + wireLength s input specs) 6006 s with
  | err => rfl
  | ok _ u =>
    simp only
    cases Owner.attach (AccountView.dataPtr (accPtr input specs 1))
      (accPtr input specs 2) (afterAccsPtr input specs + 8 + wireLength s input specs) u <;> rfl

theorem ownerSigned {s : SvmState} {input : Ptr} {specs : List SerializedAccSpec} {len : UInt64}
    (hv : ValidSerializedInput s input specs len) (three : specs.length = 3)
    (post : SvmState) (success : Owner.entry input s = .ok () post) :
    s.mem (accPtr input specs 0) = ABI.nonDupMarker ∧
    s.readU8 (accPtr input specs 0 + ABI.accIsSignerOffset) ≠ 0 := by
  have num : Input.numAccounts input s = .ok 3 s := by
    simp only [Input.numAccounts,rawLoadU64,hv.numAccsEq,three]
    rfl
  rw [Owner.entry,bind_ok_iff] at success
  obtain ⟨n,t,count,rest⟩ := success
  rw [num] at count
  cases count
  simp only [show ((3 : UInt64) == 2) = false by decide,Bool.false_eq_true,ite_false] at rest
  rw [bind_ok_iff] at rest
  obtain ⟨⟨⟩,v,valid,afterCount⟩ := rest
  have eq : v = s := (require_ok_iff ..).mp valid |>.2
  subst v
  rw [bind_ok_iff] at afterCount
  obtain ⟨args,t,parse,afterParse⟩ := afterCount
  rw [hv.parse3_valid (by omega)] at parse
  cases parse
  simp only at afterParse
  rw [bind_ok_iff] at afterParse
  obtain ⟨⟨⟩,u,owner,afterOwner⟩ := afterParse
  obtain ⟨unique,rfl⟩ := (requireNonDup_ok_iff ..).mp owner
  obtain ⟨⟨⟩,_,signer,_⟩ := (bind_ok_iff ..).mp afterOwner
  exact ⟨unique,((requireSigner_ok_iff ..).mp signer).1⟩

def marginHeader (owner acc pid : Ptr) : SolanaM Unit := do
  requireNonDup acc 2040
  requireWritable acc 2000
  requireKeyEq (AccountView.ownerPtr acc) pid Err.illegalOwner
  check ((← AccountView.dataLen acc) == 1698)
  let m := AccountView.dataPtr acc
  check ((← loadU64 m 0) == 0x30a1c450c38e1198)
  let k := AccountView.keyPtr owner
  requireKeyEq (m + 42) k Err.invalidSeeds

def marginAddress (owner acc pid : Ptr) : SolanaM Unit := do
  let m := AccountView.dataPtr acc
  let k := AccountView.keyPtr owner
  let buf ← stackAlloc 104
  storeU64 buf 64 0x6e696772616d
  seed buf 0 (buf + 64) 6
  seed buf 16 k 32
  seed buf 32 (m + 74) 4
  seed buf 48 (m + 9) 1
  check ((← createProgramAddress buf 4 pid (buf + 72)) == 0)
  requireKeyEq (buf + 72) (AccountView.keyPtr acc)

def marginLive (m fault : Ptr) : SolanaM Unit := do
  SolanaM.require ((← loadU8 m 8) == 7 && (← loadU8 m 82) == 0) fault
  check ((← loadU32 m 150) <= 16)

theorem marginParts (owner acc pid fault : Ptr) :
    Owner.requireMargin owner acc pid fault = (do
      marginHeader owner acc pid
      marginAddress owner acc pid
      marginLive (AccountView.dataPtr acc) fault : SolanaM Unit) := by
  simp only [marginHeader,marginAddress,GovernRole.assoc]
  rfl

def Authorized (s : SvmState) (owner acc pid : Ptr) : Prop :=
  let m := AccountView.dataPtr acc
  s.mem acc = ABI.nonDupMarker ∧ s.readU8 (acc+ABI.accIsWritableOffset) ≠ 0 ∧
  readPubkey s (AccountView.ownerPtr acc) = readPubkey s pid ∧
  s.readU64 (acc+ABI.accDataLenOffset) = 1698 ∧ s.readU64 m = 0x30a1c450c38e1198 ∧
  readPubkey s (m+42) = readPubkey s (AccountView.keyPtr owner)

def Live (s : SvmState) (m : Ptr) : Prop :=
  s.readU8 (m+8) = 7 ∧ s.readU8 (m+82) = 0 ∧ s.readU32 (m+150) ≤ 16

theorem headerCheck (s t : SvmState) (owner acc pid : Ptr) :
    marginHeader owner acc pid s = .ok () t ↔ Authorized s owner acc pid ∧ t = s := by
  simp [marginHeader,Authorized,Owner.check,AccountView.dataLen,bind_ok_iff,OwnerContext.one,
    requireNonDup_ok_iff,requireWritable_ok_iff,requireKeyEq_ok_iff,require_ok_iff,and_assoc]

theorem liveCheck (s t : SvmState) (m fault : Ptr) :
    marginLive m fault s = .ok () t ↔ Live s m ∧ t = s := by
  simp [marginLive,Live,Owner.check,bind_ok_iff,require_ok_iff,and_assoc]

theorem marginCheck (s t : SvmState) (owner acc pid fault : Ptr) :
    Owner.requireMargin owner acc pid fault s = .ok () t ↔
      Authorized s owner acc pid ∧ marginAddress owner acc pid s = .ok () t ∧
      Live t (AccountView.dataPtr acc) := by
  rw [marginParts]
  simp [bind_ok_iff,OwnerContext.one,headerCheck,liveCheck,and_assoc]

def Authority (s : SvmState) (input : Ptr) (specs : List SerializedAccSpec) (t : SvmState) : Prop :=
  let owner := accPtr input specs 0
  let m := accPtr input specs 1
  let pid := afterAccsPtr input specs + 8 + wireLength s input specs
  s.mem owner = ABI.nonDupMarker ∧ s.readU8 (owner+ABI.accIsSignerOffset) ≠ 0 ∧
  Authorized s owner m pid ∧ marginAddress owner m pid s = .ok () t ∧ Live t (AccountView.dataPtr m)

theorem accepted {s : SvmState} {input : Ptr} {specs : List SerializedAccSpec}
    (hv : ValidSerializedInput s input specs (wireLength s input specs))
    (sizeIx : 8 ≤ wireLength s input specs) (len : specs.length = 3)
    (ix : s.readU64 (afterAccsPtr input specs + 8) = tag) (post : SvmState) :
    Owner.entry input s = .ok () post ↔ ∃ t, Authority s input specs t ∧
      Owner.attach (AccountView.dataPtr (accPtr input specs 1)) (accPtr input specs 2)
        (afterAccsPtr input specs + 8 + wireLength s input specs) t = .ok () post := by
  constructor
  · intro ok
    obtain ⟨unique,signer⟩ := ownerSigned hv len _ ok
    rw [entryStep hv sizeIx len ix unique signer] at ok
    dsimp only at ok
    split at ok
    · contradiction
    · next _ t margin =>
      exact ⟨t,⟨unique,signer,(marginCheck ..).mp margin⟩,ok⟩
  · rintro ⟨t,⟨unique,signer,auth⟩,ok⟩
    have margin := (marginCheck s t _ _ _ 6006).mpr auth
    rw [entryStep hv sizeIx len ix unique signer]
    dsimp only
    rw [margin]
    exact ok

abbrev parent (input : Ptr) (specs : List SerializedAccSpec) :=
  AccountView.dataPtr (accPtr input specs 1)

def Accounts (s : SvmState) (input : Ptr) (specs : List SerializedAccSpec) (t u : SvmState) : Prop :=
  let market := accPtr input specs 2
  let pid := afterAccsPtr input specs + 8 + wireLength s input specs
  Authority s input specs t ∧ OwnerContext.Header t market pid ∧
    OwnerContext.address market pid t = .ok () u ∧
    OwnerContext.Eligible t u (parent input specs) (AccountView.dataPtr market)

theorem route {s : SvmState} {input : Ptr} {specs : List SerializedAccSpec}
    (hv : ValidSerializedInput s input specs (wireLength s input specs))
    (sizeIx : 8 ≤ wireLength s input specs) (len : specs.length = 3)
    (ix : s.readU64 (afterAccsPtr input specs + 8) = tag)
    {raw : CashWire.Raw} {id : UInt32} (sorted : (Membership.slots raw).Pairwise Membership.before)
    (image : ∀ t u, Accounts s input specs t u →
      OwnerIndex.Readable u (parent input specs) (accPtr input specs 2) raw id) :
    GovernProof.Success (Owner.entry input s) ↔
      (∃ t u, Accounts s input specs t u) ∧ (∃ out, Membership.update raw id = some out) := by
  constructor
  · rintro ⟨post,ok⟩
    obtain ⟨t,auth,attachOK⟩ := (accepted hv sizeIx len ix post).mp ok
    have branch := attachOK
    rw [OwnerScan.attachEq] at branch
    obtain ⟨_,_,prep,_⟩ := (bind_ok_iff ..).mp branch
    rw [OwnerIndex.prepareEq] at prep
    obtain ⟨⟨⟩,u,ctx,_⟩ := (bind_ok_iff ..).mp prep
    have valid : Accounts s input specs t u := ⟨auth,(OwnerContext.contextCheck ..).mp ctx⟩
    exact ⟨⟨t,u,valid⟩,(OwnerIndex.agreement _ _ _ _ _ _ _ ctx (image _ _ valid) sorted).mp
      ⟨post,attachOK⟩⟩
  · rintro ⟨⟨t,u,valid⟩,host⟩
    have ctx := (OwnerContext.contextCheck t u (parent input specs) (accPtr input specs 2)
      (afterAccsPtr input specs + 8 + wireLength s input specs)).mpr valid.2
    obtain ⟨post,attachOK⟩ := (OwnerIndex.agreement _ _ _ _ _ _ _ ctx (image _ _ valid) sorted).mpr host
    exact ⟨post,(accepted hv sizeIx len ix post).mpr ⟨t,valid.1,attachOK⟩⟩

end Program.OwnerEntry
