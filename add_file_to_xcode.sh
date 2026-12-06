#!/bin/bash

# This script is very basic and makes a lot of assumptions.
# It is not a robust solution for Xcode project manipulation.

set -e

PROJECT_FILE="RunMusic.xcodeproj/project.pbxproj"

# Generate UUIDs
FILE_REF_UUID="30D8554218784454AE665A00"
BUILD_FILE_UUID="30D8554218784454AE665A01"

# Add PBXFileReference
sed -i '' "s|/\* Begin PBXFileReference section \*/|&\n\t\t${FILE_REF_UUID} /* RunCardStackViewModel.swift */ = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = \"Views/ViewModels/RunCardStackViewModel.swift\"; sourceTree = \"<group>\"; };|" "$PROJECT_FILE"

# Add PBXBuildFile
sed -i '' "s|/\* Begin PBXBuildFile section \*/|&\n\t\t${BUILD_FILE_UUID} /* RunCardStackViewModel.swift in Sources */ = {isa = PBXBuildFile; fileRef = ${FILE_REF_UUID} /* RunCardStackViewModel.swift */; };|" "$PROJECT_FILE"

# Add to Views/ViewModels group
# First, create the ViewModels group
VIEWMODELS_GROUP_UUID="30D8554218784454AE66599F"
sed -i '' "s|/\* Begin PBXGroup section \*/|&\n\t\t${VIEWMODELS_GROUP_UUID} /* ViewModels */ = {\n\t\t\tisa = PBXGroup;\n\t\t\tchildren = (\n\t\t\t\t${FILE_REF_UUID} /* RunCardStackViewModel.swift */,\n\t\t\t);\n\t\t\tpath = ViewModels;\n\t\t\tsourceTree = \"<group>\";\n\t\t};|" "$PROJECT_FILE"

# Add the ViewModels group to the Views group
sed -i '' "s|59AE15DA186740FA878F5B3D /\* RunCardView.swift \*/,|&\n\t\t\t\t${VIEWMODELS_GROUP_UUID} /* ViewModels */,|" "$PROJECT_FILE"

# Add to PBXSourcesBuildPhase
sed -i '' "s|A8CF4E870368407AB51EA07E /\* RunCardView.swift in Sources \*/,|&\n\t\t\t\t${BUILD_FILE_UUID} /* RunCardStackViewModel.swift in Sources */,|" "$PROJECT_FILE"

echo "Successfully added RunCardStackViewModel.swift to the project."
