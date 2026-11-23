{-# LANGUAGE DeriveGeneric #-}
-- GitHub issues API (github-issues.json).
module AesonGeneric.GitHub where

import Data.Aeson
import Data.Char (toLower, toUpper)
import Data.Int (Int64)
import Data.Text (Text)
import Data.Time (UTCTime)
import GHC.Generics (Generic)
import AesonGeneric.Options

data Issue = Issue
  { issueUrl :: Text
  , issueRepositoryUrl :: Text
  , issueLabelsUrl :: Text
  , issueCommentsUrl :: Text
  , issueEventsUrl :: Text
  , issueHtmlUrl :: Text
  , issueId :: Int64
  , issueNodeId :: Text
  , issueNumber :: Int
  , issueTitle :: Text
  , issueUser :: User
  , issueLabels :: [Label]
  , issueState :: IssueState
  , issueLocked :: Bool
  , issueAssignee :: Maybe User
  , issueAssignees :: [User]
  , issueMilestone :: Maybe Milestone
  , issueComments :: Int
  , issueCreatedAt :: UTCTime
  , issueUpdatedAt :: UTCTime
  , issueClosedAt :: Maybe UTCTime
  , issueAuthorAssociation :: Association
  , issuePullRequest :: Maybe PullRequest
  , issueBody :: Text
  } deriving (Generic, Eq)

instance ToJSON Issue where
  toJSON = genericToJSON (snake 5)
  toEncoding = genericToEncoding (snake 5)
instance FromJSON Issue where
  parseJSON = genericParseJSON (snake 5)

data User = User
  { userLogin :: Text
  , userId :: Int64
  , userNodeId :: Text
  , userAvatarUrl :: Text
  , userGravatarId :: Text
  , userUrl :: Text
  , userHtmlUrl :: Text
  , userFollowersUrl :: Text
  , userFollowingUrl :: Text
  , userGistsUrl :: Text
  , userStarredUrl :: Text
  , userSubscriptionsUrl :: Text
  , userOrganizationsUrl :: Text
  , userReposUrl :: Text
  , userEventsUrl :: Text
  , userReceivedEventsUrl :: Text
  , userType :: UserKind
  , userSiteAdmin :: Bool
  } deriving (Generic, Eq)

instance ToJSON User where
  toJSON = genericToJSON (snake 4)
  toEncoding = genericToEncoding (snake 4)
instance FromJSON User where
  parseJSON = genericParseJSON (snake 4)

data Label = Label
  { labelId :: Int64
  , labelNodeId :: Text
  , labelUrl :: Text
  , labelName :: Text
  , labelColor :: Text
  , labelDefault :: Bool
  , labelDescription :: Maybe Text
  } deriving (Generic, Eq)

instance ToJSON Label where
  toJSON = genericToJSON (snake 5)
  toEncoding = genericToEncoding (snake 5)
instance FromJSON Label where
  parseJSON = genericParseJSON (snake 5)

data Milestone = Milestone
  { msUrl :: Text
  , msHtmlUrl :: Text
  , msLabelsUrl :: Text
  , msId :: Int64
  , msNodeId :: Text
  , msNumber :: Int
  , msTitle :: Text
  , msDescription :: Maybe Text
  , msCreator :: User
  , msOpenIssues :: Int
  , msClosedIssues :: Int
  , msState :: IssueState
  , msCreatedAt :: UTCTime
  , msUpdatedAt :: UTCTime
  , msDueOn :: Maybe UTCTime
  , msClosedAt :: Maybe UTCTime
  } deriving (Generic, Eq)

instance ToJSON Milestone where
  toJSON = genericToJSON (snake 2)
  toEncoding = genericToEncoding (snake 2)
instance FromJSON Milestone where
  parseJSON = genericParseJSON (snake 2)

data PullRequest = PullRequest
  { prUrl :: Text
  , prHtmlUrl :: Text
  , prDiffUrl :: Text
  , prPatchUrl :: Text
  } deriving (Generic, Eq)

instance ToJSON PullRequest where
  toJSON = genericToJSON (snake 2)
  toEncoding = genericToEncoding (snake 2)
instance FromJSON PullRequest where
  parseJSON = genericParseJSON (snake 2)

data IssueState = Open | Closed
  deriving (Generic, Eq)

instance ToJSON IssueState where
  toJSON = genericToJSON (enumWith (map toLower))
  toEncoding = genericToEncoding (enumWith (map toLower))
instance FromJSON IssueState where
  parseJSON = genericParseJSON (enumWith (map toLower))

-- AssocFirstTimer is FIRST_TIMER
data Association
  = AssocNone | AssocContributor | AssocMember | AssocOwner
  | AssocCollaborator | AssocFirstTimer | AssocFirstTimeContributor
  deriving (Generic, Eq)

assocOpts :: Options
assocOpts = enumWith (map toUpper . camelTo2 '_' . drop 5)

instance ToJSON Association where
  toJSON = genericToJSON assocOpts
  toEncoding = genericToEncoding assocOpts
instance FromJSON Association where
  parseJSON = genericParseJSON assocOpts

-- not User: that is the record's constructor
data UserKind = KindUser | KindBot | KindOrganization
  deriving (Generic, Eq)

instance ToJSON UserKind where
  toJSON = genericToJSON (enumWith (drop 4))
  toEncoding = genericToEncoding (enumWith (drop 4))
instance FromJSON UserKind where
  parseJSON = genericParseJSON (enumWith (drop 4))
