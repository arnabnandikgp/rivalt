import ProducerRule

namespace Program.ProducerMembers
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open ProducerRule AccountImage
variable {s : SvmState} {p d : Ptr} {a b : Raw}

theorem allowed {k : Key} (im : KeyAt s p k) :
    ProducerCode.producer p s = .ok (k == first || k == second) s := by
  have one := literal im ⟨0x0ca896419b1190f3,0x107f87bf6b88b1bf,
    0x3107511c1894a784,0xf96761022de3f3b3⟩ first (by decide)
  have two := literal im ⟨0xf529812e61496cf9,0xcd28f5f77dd8275d,
    0x2b10f1c9be5a65f3,0x35b8cd5503320b5b⟩ second (by decide)
  rw [ProducerCode.producer,MakerClock.bind one,MakerClock.bind two]
  rfl

theorem owns (v : View s p a) :
    ProducerCode.loader p s = .ok (a.account.program == upgradeable) s :=
  literal v.info.program.bytes.data ⟨0xb0a1884e91f6a802,0x2bae63f73e1510e2,
    0xd224c1163db9c200,0x00008004107a53c0⟩ upgradeable (by decide)

theorem flag (v : View s p a) :
    AccountView.isExecutable p s = .ok a.executable s := by
  change SvmStep.ok (s.readU8 (p+ABI.accIsExecutableOffset) != 0) s = _
  apply congrArg (fun b => SvmStep.ok b s)
  apply Bool.eq_iff_iff.mpr
  simpa using v.executable

theorem step (x : View s p a) (y : View s d b) :
    ProducerCode.members p d s = if identities a b then .ok () s else .err 6014 s := by
  rw [ProducerCode.members,MakerClock.bind (allowed x.info.address.bytes.data),
    MakerClock.bind (flag x),MakerClock.bind (owns x),MakerClock.bind (owns y),
    MakerClock.bind (flag y)]
  change SolanaM.require (identities a b) 6014 s = _
  cases identities a b <;> rfl

end Program.ProducerMembers
